require_relative "aligned_exit"

module NavigationFlow
  module_function
  API = "ActionView::Helpers::NavigationHelper"
  HASHES = {
    "nav134.rb"=>"839a4a9d7c76671c016019d34c22187c15cc78728bf4b651a896750985e9ce89",
    "form134.rb"=>"a33d9043e56ae66514e454d9d46b1cf46a9d84f79c01441c09b9378ce88d4cd6",
    "prevent134.rb"=>"7a04fe460790661eddef859d25fdb344993074b5fa6015ee808da6b0a4efa7a9",
    "tag128.rb"=>"55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb"
  }.freeze

  def tails(node,pairs)
    case node
    when Prism::StatementsNode then tails(node.body.last,pairs)
    when Prism::IfNode
      return if node.subsequent && !(Prism::ElseNode === node.subsequent)
      left = tails(node.statements,pairs) or return
      right = node.subsequent ? tails(node.subsequent.statements,pairs) : [:nil]
      left+right if right
    when Prism::CallNode
      return if node.safe_navigation? || node.receiver || !%i[link_to button_to].include?(node.name)
      site = [node.location.start_offset,node.location.end_offset,node.name.to_s]
      decl = "::#{API}##{node.name}"
      return unless pairs[site]&.size==2 && pairs[site].all? { _1["kind"]=="typed" && _1["method_decls"]==[decl] }
      [site]
    end
  end

  def infer(fn,pairs)
    return if fn.receiver || fn.body&.breadth_first_search { |n| %i[return_node break_node yield_node rescue_node ensure_node retry_node].include?(n.type) }
    exits = tails(fn.body,pairs) or return
    [exits.include?(:nil) ? "::String?" : "::String",exits]
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,aligned,api,path,rel,out = ARGV
  NavigationFlow::HASHES.each { |p,h| raise p unless Digest::SHA256.file(File.join(api,p)).hexdigest==h }
  d = JSON.parse(File.read(ledger))
  info = JSON.parse(File.read(aligned)).find { _1["path"]==path } or raise
  text = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(text)==info["sha"] && info["sha"]==d["sources"][path]
  pairs = info["pairs"].to_h { |k,a,b| [k,[a,b]] }
  raise unless pairs.size==info["pairs"].size
  tree = Prism.parse(text)
  raise unless tree.success?
  mod = tree.value.statements.body.first
  owner = mod.constant_path.slice
  sig = File.read(File.join(dir,rel))
  raise unless sig.lines.any? { _1.start_with?("module ::#{owner} : ::ActionView::Base") }
  mod.body.body.grep(Prism::DefNode).each do |fn|
    result,sites = NavigationFlow.infer(fn,pairs)
    next unless result
    old = sig.lines.grep(/^  def #{fn.name}: .* -> untyped$/)
    raise unless old.one?
    old = old.first.chomp
    key = [owner,"instance",fn.name.to_s]
    raise if d["evidence"].any? { _1["key"]==key }
    fresh = old.delete_suffix("untyped")+result
    d["evidence"] << {"key"=>key,"before"=>old,"after"=>fresh,"boot"=>d["boot"],"origin"=>{
      path:,sites:,api:NavigationFlow::HASHES,aligned:Digest::SHA256.file(aligned).hexdigest,
      assumes:"standard Rails lookup and normal content_tag, form_tag_with_body, prefix and capture; no nonlocal exit through block. Revoke on branch, API, dispatch or control changes."}}
    puts fresh
    sig = sig.sub(old,fresh)
  end
  nav = "action_view/helpers/navigation_helper.rbs"
  base = File.read(File.join(dir,nav))
  changed = base.dup
  %w[button_to link_to].each do |name|
    old = "  def #{name}: (?untyped name, ?untyped options, ?untyped html_options) ?{ (untyped) -> untyped } -> untyped"
    raise unless base.lines.count(old+"\n")==1
    fresh = old.delete_suffix("untyped")+"::String"
    if ENV["KEYWORD"]=="1" && name=="button_to"
      fresh = "  def button_to: (untyped url, **untyped options) ?{ (untyped) -> untyped } -> ::String\n                 | "+fresh.delete_prefix("  def button_to: ")
    end
    changed.sub!(old,fresh)
  end
  d["navigation"] = {api:NavigationFlow::HASHES,keyword:ENV["KEYWORD"]=="1",before:Digest::SHA256.hexdigest(base),after:Digest::SHA256.hexdigest(changed)}
  raise if File.exist?(out)
  {nav=>changed,rel=>sig}.each do |p,s|
    RBS::Parser.parse_signature(s)
    FileUtils.mkdir_p(File.dirname(File.join(out,p)))
    File.write(File.join(out,p),s)
  end
  File.write(out+".json",JSON.generate(d))
end
