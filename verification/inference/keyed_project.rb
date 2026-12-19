# frozen_string_literal: true
require_relative "keyed_memo"
require "fileutils"
root,base,ledger,out = ARGV
data = JSON.parse(File.read(ledger))
raise if File.exist?(out)
FileUtils.mkdir_p(out)
writes = Hash.new { |h,k| h[k]=[] }
models = {}
data.fetch("sources").each do |path,digest|
  next unless path.end_with?(".rb")
  src = File.read(File.join(root,path))
  raise path unless Digest::SHA256.hexdigest(src) == digest
  tree = Prism.parse(src)
  raise path unless tree.success?
  queue = [tree.value]
  queue.each do |n|
    queue.concat(n.compact_child_nodes)
    writes[n.name] << n if n.type.to_s.start_with?("instance_variable_") && !Prism::InstanceVariableReadNode.===(n)
  end
  models[path] = tree.value if path.start_with?("app/models/")
end
models.each do |path,tree|
  rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
  file = File.join(base,"sig/sigfactory",rel)
  next unless File.file?(file)
  text = File.read(file)
  tree.statements.body.grep(Prism::ClassNode).each do |cls|
    next unless Prism::StatementsNode === cls.body
    owner = cls.constant_path.slice.delete_prefix("::")
    next unless text.match?(/^class ::#{Regexp.escape(owner)}(?: |$)/)
    members = cls.body.body
    groups = members.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression && Prism::StatementsNode === _1.body }
    defs = groups.flat_map { _1.body.body.grep(Prism::DefNode) }.reject(&:receiver).group_by(&:name).select { |_,v| v.one? }.transform_values(&:first)
    results = {}
    emit = lambda do |name,type,origin|
      lines = text.lines.grep(/^  (?:private )?def self\.#{Regexp.escape(name)}: .*-> untyped$/)
      next unless lines.one?
      old = lines.first.chomp
      next if text.match?(/^#{Regexp.escape(old)}\n +\|/)
      fresh = old.sub(/untyped$/,type)
      text = text.sub(old,fresh)
      dst = File.join(out,rel)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,text)
      data["evidence"] << {key:[owner,"singleton",name],boot:data["boot"],before:old,after:fresh,
        origin:origin.merge(path:,line:defs.fetch(name).location.start_line,base:Digest::SHA256.file(file).hexdigest,
          assumes:"unique class storage, no external writes, ordinary freeze and Struct, stable dispatch, no reentrant mutation")}
      p [owner,name,type]
      results[name] = type
    end
    defs.each do |name,fn|
      proof = KeyedMemo.shape(fn,writes) or next
      factory = proof.fetch(:factory)
      next unless defs[factory]
      members.grep(Prism::ConstantWriteNode).each do |decl|
        ctor = decl.value
        next unless KeyedMemo.call?(ctor,:new) && ctor.receiver&.slice == "Struct"
        fields = ctor.arguments&.arguments
        next unless fields && fields.all? { Prism::SymbolNode === _1 }
        names = fields.map { _1.unescaped.to_sym }
        next unless names.include?(proof[:reader])
        type = "::#{owner}::#{decl.name}"
        next unless text.lines.grep(/^  (?:private )?def self\.#{factory}: /).map { _1.chomp.split(" -> ").last } == [type]
        emit.call(name,type,proof)
        defs.each do |consumer,method|
          next unless Prism::StatementsNode === method.body && method.body.body.one?
          call = method.body.body.first
          next unless Prism::CallNode === call && !call.block && !call.arguments && !call.safe_navigation? && KeyedMemo.plain?(call.receiver) && call.receiver.name == name
          klass,producer = KeyedMemo.projection(defs[factory],call.name,names)
          next unless klass == decl.name
          dep = [owner,"singleton",producer.to_s]
          rule = data["evidence"].find { _1["key"] == dep }
          next unless rule
          value = rule["after"].split(" -> ").last
          next unless value == "::Array[::#{owner}]"
          emit.call(consumer,value,{dependency:dep,edges:[{dispatch:[owner,"singleton",name]}],field:call.name,position:names.index(call.name)})
        end
      end
    end
    loop do
      prior = results.dup
      defs.each do |name,fn|
        next if prior.key?(name)
        result,dep,contract = KeyedMemo.consumer(fn,prior,owner)
        next unless result
        emit.call(name,result,{dependency:[owner,"singleton",dep],contract:})
      end
      break if results == prior
    end
  end
end
File.write(out+".json",JSON.generate(data))
