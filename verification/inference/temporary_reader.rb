# frozen_string_literal: true
require_relative "memo_scope"
module TemporaryReader
  module_function
  def nodes(n)
    all = [n]
    all.each { all.concat(_1.compact_child_nodes) }
    all
  end
  def producer(fn,constants)
    return unless !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.size==1
    join = fn.body.body.first
    return unless Prism::CallNode === join && join.name==:join && !join.safe_navigation? && !join.arguments && !join.block
    map = join.receiver
    return unless Prism::CallNode === map && map.name==:map && !map.arguments && !map.safe_navigation? && Prism::BlockNode === map.block
    return if nodes(map.block).any? { |n| %i[break_node return_node yield_node rescue_node redo_node].include?(n.type) }
    times = map.receiver
    return unless Prism::CallNode === times && times.name==:times && !times.safe_navigation? && !times.arguments && !times.block
    value = times.receiver
    value = constants[value.name] if Prism::ConstantReadNode === value
    return unless Prism::IntegerNode === value
    {type:"::String",site:join.location.start_offset,rule:"Integer#times.map with block yields Array; normal Array#join"}
  end
  def flow(cls,attr,producers,texts)
    name = attr.to_s
    return unless texts.sum { _1.scan(/(?<!\w)#{Regexp.escape(name)}\s*=(?!=|>)/).size }==2
    return if texts.any? { _1.match?(/@#{Regexp.escape(name)}\b|\b#{Regexp.escape(name)}:/) }
    writes = nodes(cls).grep(Prism::CallNode).select { _1.name.to_s==name+"=" }
    return unless writes.size==1
    write = writes.first
    return unless Prism::SelfNode === write.receiver && write.arguments&.arguments&.size==1
    arg = write.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.depth.zero? && arg.name==attr
    fn = cls.body.body.grep(Prism::DefNode).find { nodes(_1).include?(write) }
    return unless fn && !fn.receiver && Prism::StatementsNode === fn.body
    init = fn.body.body.first
    return unless Prism::LocalVariableWriteNode === init && init.name==attr
    return if nodes(fn).any? { |n| n!=init && n.respond_to?(:name) && n.name==attr && !(Prism::LocalVariableReadNode === n) }
    source = init.value
    return unless Prism::CallNode === source && source.receiver&.slice=="self.class" && !source.arguments && !source.block && producers[source.name]
    {source:source.name,sites:[init.location.start_offset,write.location.start_offset],nil_before_write:true}
  end
end
if $PROGRAM_NAME==__FILE__
  app,root,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  texts.each do |path,src|
    next unless path.start_with?("app/models/") && src.include?("attr_accessor") && path.end_with?(".rb")
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    sig = File.read(file)
    tree = Prism.parse(src)
    raise path unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      next unless Prism::StatementsNode === cls.body && sig.lines[1].start_with?("class ::#{owner} <")
      body = cls.body.body
      constants = body.grep(Prism::ConstantWriteNode).to_h { [_1.name,_1.value] }
      producers = {}
      body.grep(Prism::SingletonClassNode).each do |sc|
        next unless Prism::SelfNode === sc.expression && Prism::StatementsNode === sc.body
        sc.body.body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
          proof = TemporaryReader.producer(fn,constants) or next
          producers[fn.name]=proof
        end
      end
      next if producers.empty?
      edits = producers.map { |name,proof| ["singleton",name,"::String",proof] }
      body.grep(Prism::CallNode).each do |macro|
        next unless macro.name==:attr_accessor && !macro.receiver && macro.arguments
        macro.arguments.arguments.grep(Prism::SymbolNode).each do |sym|
          name = sym.unescaped.to_sym
          flow = TemporaryReader.flow(cls,name,producers,texts.values) or next
          next unless %w[1 probe].include?(ENV["STABLE_READER"])
          edits << ["instance",name,"(::String | nil)",flow]
        end
      end
      edits.each do |kind,name,type,proof|
        key = [owner,kind,name.to_s]
        next if data["evidence"].any? { _1["key"]==key }
        old = "  def #{kind=="singleton" ? "self." : ""}#{name}: () ?{ (?) -> untyped } -> untyped"
        next unless sig.lines.map(&:chomp).count(old)==1
        fresh = old.sub(/untyped$/,type)
        if kind=="instance" && ENV["STABLE_READER"]=="1"
          next if body.grep(Prism::DefNode).any? { _1.name.to_s==name.to_s }
          reads = TemporaryReader.nodes(cls).grep(Prism::CallNode).select { _1.name.to_s==name.to_s }
          next unless reads.size==2 && reads.all? { !_1.receiver && !_1.arguments && !_1.block }
          next unless body.grep(Prism::DefNode).any? { |m|
            next false unless Prism::StatementsNode === m.body && m.body.body.size==1
            guard = m.body.body.first
            next false unless Prism::IfNode === guard && !guard.subsequent && reads.include?(guard.predicate) && guard.statements&.body&.size==1
            send = guard.statements.body.first
            Prism::CallNode === send && send.receiver&.slice=="self.class" && send.arguments&.arguments==reads.reject { _1==guard.predicate }
          }
          proof[:stable] = "generated plain ivar read twice with only standard Object#class between; no concurrent mutation, prepend, override or lazy loading"
          fresh = fresh.sub("  def ","  %a{pure} def ")
        end
        sig = sig.sub(old,fresh)
        dst = File.join(out,rel)
        FileUtils.mkdir_p(File.dirname(dst))
        File.write(dst,sig)
        edges = proof[:source] ? [{dispatch:[owner,"singleton",proof[:source].to_s]}] : []
        data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,proof:,edges:,
          assumes:"standard core dispatch, no outside setters, mass assignment, reflective mutation, inherited overrides or other writers. Withdraw on source, caller or boot change."}}
        p fresh
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
