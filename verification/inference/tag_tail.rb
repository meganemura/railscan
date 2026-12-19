require_relative "tag_builder_flow"

module TagTail
  module_function
  def edge(fn,pairs)
    return unless Prism::StatementsNode === fn.body && !fn.receiver
    return if fn.body.breadth_first_search { |n| %i[return_node break_node yield_node rescue_node ensure_node].include?(n.type) }
    call = fn.body.body.last
    return unless Prism::CallNode === call && !call.safe_navigation? && call.receiver&.slice=="tag" &&
      Prism::CallNode === call.receiver && !call.receiver.receiver && !call.receiver.block
    name = call.name.to_s
    return unless name.match?(/\A[a-z][a-z0-9_]*\z/)
    sites = [call.receiver,call].map { |n| [n.location.start_offset,n.location.end_offset,n.name.to_s] }
    return unless sites.all? do |k|
      a,b = pairs[k]
      a && b && a["kind"]=="typed" && a["method_decls"]&.one? &&
        a.values_at("method_decls","kind","return_type")==b.values_at("method_decls","kind","return_type")
    end
    get,send = sites.map { pairs.fetch(_1).first }
    return unless get["return_type"]==TagBuilderFlow::BUILDER &&
      send["method_decls"]==[TagBuilderFlow::BUILDER+"#"+name]
    [name,sites,send["return_type"]]
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,aligned,api,path,rel,out = ARGV
  d = JSON.parse(File.read(ledger))
  raise unless d["tag_builder"]["sha"]==Digest::SHA256.file(api).hexdigest && File.read(api).include?("tag_string(name, options, *args, escape: escape, &block)")
  info = JSON.parse(File.read(aligned)).find { _1["path"]==path } or raise
  text = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(text)==info["sha"] && info["sha"]==d["sources"][path]
  pairs = info["pairs"].to_h { |k,a,b| [k,[a,b]] }
  raise unless pairs.size==info["pairs"].size
  tree = Prism.parse(text)
  raise unless tree.success?
  mod = tree.value.statements.body.first
  owner = mod.constant_path.slice
  while mod.body.body.one? && Prism::ModuleNode === mod.body.body.first
    mod = mod.body.body.first
    owner += "::"+mod.constant_path.slice
  end
  builder = "action_view/helpers/tag_helper/tag_builder.rbs"
  files = [rel,builder].to_h { [_1,File.read(File.join(dir,_1))] }
  raise unless files[rel].lines.any? { _1.match?(/^module ::#{Regexp.escape(owner)}( |$)/) }
  mod.body.body.grep(Prism::DefNode).each do |fn|
    name,sites,result = TagTail.edge(fn,pairs)
    next unless name
    custom = !d["tag_builder"]["elements"].include?(name)
    if custom
      next if ENV["HOLD_CUSTOM"] || !name.include?("_") || result!="untyped"
      old = "  def #{name}: (?untyped content, ?escape: untyped, **untyped options) ?{ (?) -> untyped } -> untyped"
      raise unless files[builder].lines.count(old+"\n")==1
      files[builder] = files[builder].sub(old,old.delete_suffix("untyped")+"::String")
    else
      next unless result=="::String"
    end
    lines = files[rel].lines.grep(/^  def #{fn.name}: .* -> untyped$/)
    raise unless lines.one?
    old = lines.first.chomp
    key = [owner,"instance",fn.name.to_s]
    entry = d["evidence"].find { _1["key"]==key }
    unless entry
      entry = {"key"=>key,"before"=>old,"after"=>old,"origin"=>{},"boot"=>d["boot"]}
      d["evidence"] << entry
    end
    raise unless entry["after"].chomp==old
    entry["after"] = old.delete_suffix("untyped")+"::String"
    entry["origin"]["tag_tail"] = {sites:,path:,name:,custom:,aligned:Digest::SHA256.file(aligned).hexdigest,
      assumes:"standard builder lookup and ordinary completion, no nonlocal block exit; custom requires no concrete method before method_missing, standard dasherize/validation and tag_string. Generated stub alone is not lookup proof. Revoke on lookup, API or block change."}
    files[rel] = files[rel].sub(old,entry["after"])
    puts entry["after"]
  end
  raise if File.exist?(out)
  files.each do |p,s|
    next if s==File.read(File.join(dir,p))
    FileUtils.mkdir_p(File.dirname(File.join(out,p)))
    File.write(File.join(out,p),s)
    d["tag_builder"]["edits"][p] = [Digest::SHA256.file(File.join(dir,p)).hexdigest,Digest::SHA256.hexdigest(s)]
  end
  File.write(out+".json",JSON.generate(d))
end
