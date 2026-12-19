# frozen_string_literal: true
require "prism"
require "json"
require "digest"
require "fileutils"

module CollectionResult
  module_function

  def call(n,name)
    Prism::CallNode === n && n.name == name && !n.safe_navigation?
  end

  def field(write,types)
    return unless Prism::InstanceVariableWriteNode === write
    map = write.value
    return unless call(map,:map) && !map.arguments && Prism::BlockNode === map.block
    src = map.receiver
    return unless call(src,:Array) && !src.receiver && !src.block && src.arguments&.arguments&.one?
    block = map.block
    args = block.parameters&.parameters
    return unless args && args.compact_child_nodes.one? && Prism::RequiredParameterNode === args.requireds.first
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    op = block.body.body.first
    return unless Prism::CallNode === op && !op.receiver && !op.block && op.arguments&.arguments&.one?
    item = op.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === item && item.name == args.requireds.first.name && item.depth.zero?
    dep = ["instance",op.name.to_s]
    type = types[dep]
    return unless type && /\A(?:::[A-Z]\w*)+\z/.match?(type)
    ["::Array[#{type}]",[dep],"Array coercion and fresh map, no later element mutation, normal construction before reads"]
  end

  def scalar(node,types,owner)
    return ["::String",[],"string literal"] if Prism::StringNode === node
    if call(node,:hexdigest) && !node.block && node.receiver&.slice == "ActiveSupport::Digest" && node.arguments&.arguments&.one?
      join = node.arguments.arguments.first
      return unless call(join,:join) && !join.block && join.arguments&.arguments&.one? && Prism::StringNode === join.arguments.arguments.first
      map = join.receiver
      return unless call(map,:map) && !map.arguments && Prism::BlockArgumentNode === map.block && Prism::SymbolNode === map.block.expression
      src = map.receiver
      return unless Prism::CallNode === src && !src.receiver && !src.arguments && !src.block
      deps = [["singleton",src.name.to_s],["instance",map.block.expression.unescaped]]
      return unless types[deps.first] == "::Array[::#{owner}]" && types[deps.last] == "::String"
      return ["::String",deps,"typed map and join, standard ActiveSupport::Digest.hexdigest"]
    end
    if Prism::CallNode === node && !node.safe_navigation? && !node.block
      case node.name
      when :to_s
        return ["::String",[],"standard to_s on normal completion"] unless node.arguments
      when :strip,:upcase,:downcase,:delete
        return if node.name == :delete ? !(node.arguments&.arguments&.all? { Prism::StringNode === _1 }) : node.arguments
        return scalar(node.receiver,types,owner)
      end
    end
    nil
  end

  def method_result(fn,types,owner)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    return if fn.body.breadth_first_search { |n| %i[return_node break_node block_node yield_node lambda_node].include?(n.type) }
    body = fn.body.body.first
    if Prism::IfNode === body && Prism::ElseNode === body.subsequent
      branches = [body.statements,body.subsequent.statements]
      return unless branches.all? { _1&.body&.one? }
      results = branches.map { scalar(_1.body.first,types,owner) }
      return unless results.all? && results.map(&:first).uniq.one?
      return [results.first.first,results.flat_map { _1[1] }.uniq,results.map(&:last)]
    end
    scalar(body,types,owner)
  end
end

if $PROGRAM_NAME == __FILE__
  app,base,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  writes = Hash.new { |h,k| h[k]=[] }
  models = {}
  data.fetch("sources").each do |path,sha|
    next unless path.end_with?(".rb")
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src) == sha
    tree = Prism.parse(src)
    raise path unless tree.success?
    q = [tree.value]
    q.each do |n|
      q.concat(n.compact_child_nodes)
      writes[n.name] << n if n.type.to_s.start_with?("instance_variable_") && !Prism::InstanceVariableReadNode.===(n)
    end
    models[path] = tree.value if path.start_with?("app/models/")
  end
  prior = data["evidence"].dup
  models.each do |path,tree|
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    sig = File.join(base,"sig/sigfactory",rel)
    next unless File.file?(sig)
    text = File.read(sig)
    tree.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice.delete_prefix("::")
      next unless Prism::StatementsNode === cls.body && text.match?(/^class ::#{Regexp.escape(owner)}(?: |$)/)
      types = prior.filter_map do |row|
        o,k,n = row.fetch("key")
        [[k,n],row.fetch("after").split(" -> ").last] if o == owner
      end.to_h
      base_methods = text.lines.drop(1).take_while { !_1.start_with?("end") }
      base_methods.each do |line|
        if (m = /^  def (\w+): \(\) \?\{ \(\?\) -> untyped \} -> ::String$/.match(line))
          types[["instance",m[1]]] ||= "::String"
        end
      end
      members = cls.body.body
      readers = members.grep(Prism::CallNode).select { _1.name == :attr_reader && !_1.receiver }.flat_map { |m| m.arguments.arguments.grep(Prism::SymbolNode).map(&:unescaped) }
      emit = lambda do |kind,name,node,proof|
        next unless proof
        result,needs,axiom = proof
        prefix = kind == "singleton" ? "self." : ""
        lines = text.lines.grep(/^  (?:private )?def #{Regexp.escape(prefix+name)}: .*-> untyped$/)
        next unless lines.one?
        old = lines.first.chomp
        next if text.match?(/^#{Regexp.escape(old)}\n +\|/)
        fresh = old.sub(/untyped$/,result)
        text = text.sub(old,fresh)
        dst = File.join(out,rel)
        FileUtils.mkdir_p(File.dirname(dst))
        File.write(dst,text)
        edges = needs.filter_map { |k,n| {dispatch:[owner,k,n]} if prior.any? { _1["key"] == [owner,k,n] } }
        data["evidence"] << {key:[owner,kind,name],boot:data["boot"],before:old,after:fresh,
          origin:{path:,line:node.location.start_line,base:Digest::SHA256.file(sig).hexdigest,edges:,axiom:,needs:,
            assumes:"ordinary dispatch and standard methods, all initializers and writers covered, no external writes"}}
        p [owner,name,result]
      end
      members.each do |member|
        singleton = Prism::SingletonClassNode === member && Prism::SelfNode === member.expression
        nodes = singleton && Prism::StatementsNode === member.body ? member.body.body : [member]
        nodes.grep(Prism::DefNode).reject(&:receiver).each do |fn|
          if fn.name == :initialize && !singleton && Prism::StatementsNode === fn.body
            next if fn.body.breadth_first_search { |n| n.type == :return_node }
            fn.body.body.grep(Prism::InstanceVariableWriteNode).each do |w|
              name = w.name.to_s.delete_prefix("@")
              next unless writes[w.name] == [w] && readers.include?(name)
              emit.call("instance",name,w,CollectionResult.field(w,types))
            end
          elsif singleton
            emit.call("singleton",fn.name.to_s,fn,CollectionResult.method_result(fn,types,owner))
          end
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
