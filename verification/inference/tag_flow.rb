require_relative "roundtrip_reader"

module TagFlow
  module_function
  def tag(fn,api)
    return unless !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call && !call.safe_navigation? && call.receiver&.slice=="tag" &&
      Prism::CallNode === call.receiver && !call.receiver.receiver && !call.receiver.block &&
      (!call.block || (Prism::BlockArgumentNode === call.block && !call.block.expression))
    return if call.breadth_first_search { |n| %i[return_node yield_node block_node break_node].include?(n.type) }
    line = api.lines.index { _1.strip=="define_element :#{call.name}, code_generator: code_generator" }
    [call.name,line+1,call.location.start_offset] if line
  end

  def args(text,name,count)
    return unless count>1 && text.scan(/\b#{name}\b/).one?
    tag = text.scan(/<%=\s*(#{name}\(\w+, [^%]*?\)) do\s*%>/)
    return unless tag.one?
    tree = Prism.parse(tag.first.first)
    return unless tree.success? && tree.value.statements.body.one?
    call = tree.value.statements.body.first
    return unless Prism::CallNode === call && call.name.to_s==name && !call.receiver && !call.block
    first,*rest = call.arguments.arguments
    return unless rest.size+1==count && rest.all? { Prism::StringNode === _1 }
    return unless first.slice.match?(/\A\w+\z/)
    # Keep the original block and all writes. Check that the call is
    # directly in the same statement list as its first argument's origin.
    tags = text.scan(/<%(=?)(.*?)%>/m)
    return unless tags.size==text.scan("<%").size && tags.size==text.scan("%>").size
    ast = Prism.parse(tags.map { _1.last.strip }.join("\n"))
    return unless ast.success?
    nodes = [ast.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    uses = nodes.grep(Prism::CallNode).select { _1.name.to_s==name }
    return unless uses.one?
    use = uses.first
    read = use.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === read
    refs = nodes.select { _1.respond_to?(:name) && _1.name==read.name && !Prism::LocalVariableReadNode.equal?(_1.class) }
    return unless refs.one? && Prism::LocalVariableWriteNode === refs.first && refs.first.depth==read.depth
    write = refs.first
    origin = write.value
    return unless Prism::CallNode === origin && !origin.receiver && !origin.block && origin.name.to_s.end_with?("_url")
    return unless nodes.grep(Prism::StatementsNode).any? { |s| s.body.include?(use) && s.body.take_while { _1!=use }.include?(write) }
    origin.name.to_s
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,api_path,out = ARGV
  sha = Digest::SHA256.file(api_path).hexdigest
  raise unless sha=="55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb"
  api = File.read(api_path)
  d = JSON.parse(File.read(ledger))
  texts = d["sources"].to_h do |p,h|
    src = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(src)==h
    [p,src]
  end
  contracts = AlignedExit.contracts(dir)
  files = {}
  texts.each do |path,src|
    next unless path.start_with?("app/helpers/") && path.end_with?(".rb")
    rel = path.delete_prefix("app/helpers/").sub(/\.rb$/,".rbs")
    next unless File.file?(File.join(dir,rel))
    sig = File.read(File.join(dir,rel))
    tree = Prism.parse(src)
    raise unless tree.success?
    mod = tree.value.statements.body.first
    next unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    next unless sig.lines.any? { _1.start_with?("module ::#{owner} : ::ActionView::Base") }
    mod.body.body.grep(Prism::DefNode).each do |fn|
      edge = TagFlow.tag(fn,api) or next
      lines = sig.lines.grep(/^  def #{fn.name}: .* -> untyped$/)
      next unless lines.one?
      old = lines.first.chomp
      fresh = old.delete_suffix("untyped")+"::String"
      params = fn.parameters&.requireds.to_a
      sites = texts.filter_map do |p,text|
        next if p==path || !text.match?(/\b#{fn.name}\b/)
        next unless p.end_with?(".erb")
        route = TagFlow.args(text,fn.name.to_s,params.size)
        defs = contracts.select { |k,v| k.last==route && k[1]=="instance" }
        [p,route,defs.to_a] if route && !defs.empty? && defs.values.all? { _1[:types].uniq==["::String"] }
      end
      total = texts.values.sum { _1.scan(/\b#{fn.name}\b/).size }
      if sites.any? && total==sites.size+1
        params.each { |p| fresh.sub!("untyped #{p.name}","::String #{p.name}") or raise }
      end
      key = [owner,"instance",fn.name.to_s]
      row = d["evidence"].find { _1["key"]==key }
      unless row
        row = {"key"=>key,"boot"=>d["boot"],"before"=>old,"after"=>old,"origin"=>{}}
        d["evidence"] << row
      end
      raise unless row["after"].chomp==old
      row["after"] = fresh
      row["origin"]["tag_flow"] = {path:,sha:,edge:,sites:,total:,assumes:"standard ActionView tag builder define_element -> tag_string -> content_tag_string -> html_safe String, no overrides or nonlocal block exits, closed template sites for arguments. Revoke on lookup, templates, block effects or API change."}
      sig = sig.sub(old,fresh)
      files[rel] = sig
      puts fresh
    end
  end
  raise if files.empty? || File.exist?(out)
  files.each { |rel,sig| FileUtils.mkdir_p(File.dirname(File.join(out,rel)));File.write(File.join(out,rel),sig) }
  File.write(out+".json",JSON.generate(d))
end
