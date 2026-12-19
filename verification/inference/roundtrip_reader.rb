# frozen_string_literal: true
require_relative "aligned_exit"

module RoundtripReader
  module_function
  def shape(cls)
    defs = cls.body.body.grep(Prism::DefNode)
    init = defs.find { _1.name==:initialize }
    return unless init && init.parameters.requireds.one?
    arg = init.parameters.requireds.first.name
    return unless init.body.slice=="@#{arg} = #{arg}" && cls.body.body.any? { _1.slice=="attr_reader :#{arg}" }
    nodes = [cls]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return unless nodes.count { |n| n.type.to_s.start_with?("instance_variable_") && n.type!=:instance_variable_read_node && n.name==:"@#{arg}" }==1
    return if nodes.grep(Prism::CallNode).any? { %i[attr_writer attr_accessor instance_variable_set remove_instance_variable].include?(_1.name) }
    return unless nodes.grep(Prism::CallNode).count { _1.name==:new && !_1.receiver }==1
    defs.each do |fn|
      next if fn.receiver || fn.parameters
      m = fn.body.slice.match(/\Aself\.class\.(\w+)\.generate\(@#{arg}, purpose: :(\w+)\)\z/)
      next unless m
      target = defs.find do |f|
        next unless Prism::SelfNode === f.receiver && f.parameters&.requireds&.one?
        f.body.slice=="new #{m[1]}.verify(#{f.parameters.requireds.first.name}, purpose: :#{m[2]})"
      end
      return [arg.to_s,fn.name.to_s,m[1],m[2],target.name.to_s] if target
    end
    nil
  end

  def template(text,helper)
    calls = text.scan(/<%=\s*#{helper}\((\w+)\)\s*%>/)
    return unless calls.one? && text.scan(/\b#{helper}\b/).one?
    arg = calls.first.first
    assigns = text.scan(/<%\s*#{arg} = (\w+_url)\([^%]*?\)\s*%>/)
    return unless assigns.one? && text.scan(/\b#{arg}\s*[|&+]*=(?!=)/).one?
    # Ordering in the template alone does not imply initialization. Only
    # accept a direct assignment and use in the same Ruby statement list.
    tags = text.scan(/<%(=?)(.*?)%>/m)
    return unless tags.size==text.scan("<%").size && tags.size==text.scan("%>").size
    return if tags.any? { |_,body| body.start_with?("%","-","#","=") }
    tree = Prism.parse(tags.map { |_,body| body.strip }.join("\n"))
    return unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    writes = nodes.select do |n|
      n.respond_to?(:name) && n.name.to_s==arg &&
        (n.type.to_s.start_with?("local_variable_") || n.type.to_s.end_with?("parameter_node")) &&
        !n.is_a?(Prism::LocalVariableReadNode)
    end
    return unless writes.one? && Prism::LocalVariableWriteNode === writes.first
    write = writes.first
    route = write.value
    return unless Prism::CallNode === route && !route.receiver && !route.block &&
      route.name.to_s==assigns.first.first
    nodes.grep(Prism::StatementsNode).each do |stmts|
      i = stmts.body.index(write) or next
      stmts.body.drop(i+1).each do |call|
        next unless Prism::CallNode === call && call.name.to_s==helper && !call.receiver &&
          !call.block && call.arguments&.arguments&.one?
        read = call.arguments.arguments.first
        return route.name.to_s if Prism::LocalVariableReadNode === read &&
          read.name==write.name && read.depth==write.depth
      end
    end
    nil
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,path,hpath,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data["sources"].to_h do |p,sha|
    src = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(src)==sha
    [p,src]
  end
  cls,mod = [path,hpath].map do |p|
    t = Prism.parse(texts.fetch(p))
    raise unless t.success?
    t.value.statements.body.first
  end
  owner = cls.constant_path.slice
  arg,encode,codec,purpose,decode = RoundtripReader.shape(cls)
  raise unless arg
  helper = mod.body.body.grep(Prism::DefNode).select do |f|
    f.parameters&.requireds&.one? && f.body.body.first.slice.match?(/\A\w+ = #{owner}\.new\(#{f.parameters.requireds.first.name}\)\z/)
  end
  raise unless helper.one?
  name = helper.first.name.to_s
  param = helper.first.parameters.requireds.first.name.to_s
  routes = {}
  sites = []
  texts.each do |p,src|
    if src.include?(name) && p!=hpath
      route = RoundtripReader.template(src,name)
      raise p unless route && p.end_with?(".erb")
      routes[p]=route
    end
    next unless src.include?(owner)
    raise p if src.match?(/#{owner}\.allocate/)
    next unless src.match?(/#{owner}\s*\.\s*new/)
    t = Prism.parse(src)
    raise p unless t.success?
    nodes = [t.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::CallNode).each do |n|
      next unless n.receiver&.slice==owner && n.name==:new
      raise p unless n.arguments&.arguments&.one?
      value = n.arguments.arguments.first
      raise p unless Prism::StringNode === value ||
        (p==hpath && value.slice==param && n.location.start_offset==helper.first.body.body.first.value.location.start_offset)
      sites << [p,n.location.start_offset]
    end
  end
  raise unless routes.any? && sites.any? { _1.first==hpath }
  contracts = AlignedExit.contracts(dir)
  edges = routes.values.uniq.map do |route|
    arms = contracts.select { |k,_| k.last==route && k[1]=="instance" }
    raise route if arms.empty? || arms.values.any? { _1[:types].uniq!=["::String"] }
    arms.to_a
  end
  raise unless contracts.fetch([owner,"singleton",codec])[:types].uniq==["::ActiveSupport::MessageVerifier"]
  rows = [[hpath,mod.constant_path.slice,name,param],[path,owner,encode,nil]]
  if ENV["CLOSED_HISTORY"]=="1"
    rows.concat([[path,owner,"initialize",arg],[path,owner,arg,nil]])
  end
  raise if File.exist?(out)
  files = {}
  rows.each do |p,who,method,input|
    rel = p.sub(%r{\Aapp/(models|helpers)/},"").sub(/\.rb$/,".rbs")
    sig = files[rel] ||= File.read(File.join(dir,rel))
    lines = sig.lines.grep(/^  def #{method}: /)
    raise unless lines.one? && sig.lines.any? { _1.match?(/^(class|module) ::#{who}( |$)/) }
    old = lines.first.chomp
    fresh = input ? old.sub("(untyped #{input})","(::String #{input})") : old.sub(/ -> untyped$/," -> ::String")
    raise if old==fresh
    key = [who,"instance",method]
    raise if data["evidence"].any? { _1["key"]==key }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>old,"after"=>fresh,"origin"=>{
      path:,hpath:,edges:,routes:,sites:,encode:,decode:,codec:,purpose:,closed_history:ENV["CLOSED_HISTORY"]=="1",
      assumes:"ordinary route lookup, closed direct calls and templates, standard verifier generate returns String; constructor and reader additionally require all accepted past and external issuers for this purpose produce strings with type-preserving conversion, no alternate writes or creation. Revoke on issuer, serializer, template, lookup, or writer change."}}
    files[rel] = sig.sub(old,fresh)
    puts fresh
  end
  files.each { |rel,sig| FileUtils.mkdir_p(File.dirname(File.join(out,rel)));File.write(File.join(out,rel),sig) }
  File.write(out+".json",JSON.generate(data))
end
