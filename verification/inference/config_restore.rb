# frozen_string_literal: true
require_relative "aligned_exit"

module ConfigRestore
  module_function
  def nodes(root)
    result = []
    root.breadth_first_search { |n| result << n; false }
    result
  end

  def input(call,index,constant,snapshot)
    return if call.receiver || call.block
    args = call.arguments&.arguments || []
    if args.any? { Prism::SplatNode === _1 }
      return :restore if args.one? && args.first.slice=="*#{snapshot}"
      return
    end
    return if args.any? { Prism::KeywordHashNode === _1 || Prism::ForwardingArgumentsNode === _1 }
    return :default if args.size<=index
    case arg = args[index]
    when Prism::NilNode then :nil
    when Prism::StringNode, Prism::InterpolatedStringNode then :string
    when Prism::ConstantReadNode then :constant if arg.slice==constant
    end
  end

  def propagate(seeds,edges)
    types = Hash.new { |h,k| h[k]=[] }
    seeds.each { |k,v| types[k] |= v }
    loop do
      changed = false
      edges.each do |from,to|
        more = types[from]-types[to]
        next if more.empty?
        types[to].concat(more)
        changed = true
      end
      break unless changed
    end
    types
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,helper,file,model,method,field,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  read = lambda do |path|
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src)==data["sources"][path]
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value
  end
  scope = read.call(helper).statements.body.first
  fn = scope.body.body.grep(Prism::DefNode).select { _1.name.to_s==method }.fetch(0)
  raise unless fn.parameters.compact_child_nodes==fn.parameters.optionals
  index = fn.parameters.optionals.index { _1.name.to_s==field } or raise
  default = fn.parameters.optionals[index].value
  raise unless Prism::ConstantReadNode === default
  defs = scope.body.body.grep(Prism::ConstantWriteNode).select { _1.name==default.name }
  raise unless defs.one? && [Prism::StringNode,Prism::InterpolatedStringNode].include?(defs.first.value.class)
  write = fn.body.body.last
  raise unless Prism::CallNode === write && write.name.to_s==field+"=" &&
    write.arguments.arguments.first.slice==field && fn.body.body.all? { Prism::CallNode === _1 && _1.attribute_write? }
  config = write.receiver.slice
  raise unless /\ARails\.configuration\.x\.\w+\z/.match?(config)
  boot = config.sub("Rails.configuration","config")
  all = ConfigRestore.nodes(scope)
  saves = all.grep(Prism::InstanceVariableWriteNode).select do |n|
    v = n.value
    Prism::CallNode === v && v.receiver&.slice==config && v.name==:values_at &&
      v.arguments.arguments[index]&.slice==":"+field
  end
  raise unless saves.one?
  snapshot = saves.first.name
  sites = []
  sources = {}
  writers = []
  Dir.glob("{app,lib,test,config,db}/**/*.rb",base:app).sort.each do |path|
    src = File.read(File.join(app,path))
    next unless [method,config,boot,snapshot.to_s,default.slice].any? { src.include?(_1) }
    sources[path] = Digest::SHA256.hexdigest(src)
    tree = Prism.parse(src)
    raise unless tree.success?
    ConfigRestore.nodes(tree.value).each do |n|
      if Prism::CallNode === n && n.name.to_s==method
        kind = ConfigRestore.input(n,index,default.slice,snapshot) or raise path
        raise if kind==:restore && path!=helper
        sites << [path,n.location.start_offset,kind]
      elsif Prism::CallNode === n && n.name.to_s==field+"=" && [config,boot].include?(n.receiver&.slice)
        if path==helper && n.slice==write.slice
          writers << :argument
        elsif path=="config/application.rb" && /\AENV\["\w+"\]\.presence\z/.match?(n.arguments.arguments.first.slice)
          writers << :env
        else
          raise path
        end
      elsif Prism::ConstantWriteNode === n && n.name==default.name && path!=helper
        raise path
      elsif n.respond_to?(:name) && n.name==snapshot && ![Prism::InstanceVariableReadNode,Prism::InstanceVariableWriteNode].include?(n.class)
        raise path
      elsif Prism::InstanceVariableWriteNode === n && n.name==snapshot && (path!=helper || n.slice!=saves.first.slice)
        raise path
      end
    end
  end
  raise unless writers.sort==[:argument,:env] && sites.any? { _1.last==:restore }
  edges = [[:config,:snapshot],[:snapshot,:arg],[:arg,:config],[:config,:reader]]
  types = ConfigRestore.propagate({config:%w[String nil],arg:sites.reject { _1.last==:restore }.map { _1.last==:nil ? "nil" : "String" }},edges)
  raise unless types.values.all? { _1.sort==%w[String nil] }
  path = "app/models/#{model}.rb"
  top = read.call(path).statements.body.first
  reader = top.body.body.grep(Prism::DefNode).find { _1.name.to_s==field } or raise
  a,b = reader.body.body
  raise unless reader.body.body.size==2 && a.slice=="#{field} = #{config}.#{field}" &&
    Prism::IfNode === b && !b.subsequent && b.statements.slice==field &&
    /\A#{field}\.to_s\.length >= [A-Z_]+\z/.match?(b.predicate.slice)
  [[file,method],[model,field]].each do |rel,name|
    sig = File.read(File.join(root,rel+".rbs"))
    key = [sig.lines[1].split[1].delete_prefix("::"),"instance",name]
    before = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(name)}: .* -> untyped$/).fetch(0)
    after = before.sub(/ -> untyped$/," -> ::String?")
    if rel==file
      raise unless after.include?("?untyped #{field}")
      after = after.sub("?untyped #{field}","?::String? #{field}")
    end
    prior = data["evidence"].select { _1["key"]==key }
    raise unless prior.empty? || (prior.one? && prior.first["after"]==before)
    data["evidence"].delete(prior.first) unless prior.empty?
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{prior:,sources:,sites:,writers:,edges:,types:,index:,field:,snapshot:,
        assumes:"Standard ENV, presence and OrderedOptions. Unique helper, literal/default or saved tuple, matching values_at order. No external overrides, aliases or reflective writes. Revoke on any caller, source, API or test lifecycle change."}}
    puts after
    sig = sig.sub(before) { after }
    RBS::Parser.parse_signature(sig)
    target = File.join(out,rel+".rbs")
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target,sig)
  end
  File.write(out+".json",JSON.generate(data))
end
