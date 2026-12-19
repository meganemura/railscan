require_relative "forward_exit"

def request_tail(nodes)
  last=nodes.last
  return unless Prism::IfNode===last && !last.subsequent
  setter=last.statements.body.last
  return unless Prism::CallNode===setter && setter.attribute_write? && !setter.safe_navigation? && setter.arguments.arguments.one?
  arg=setter.arguments.arguments.first
  return unless Prism::CallNode===arg && arg.name==:[] && arg.receiver.slice=="params" && arg.arguments.arguments.one? &&
    Prism::SymbolNode===arg.arguments.arguments.first && !arg.block
  {source:arg.slice,guard:last.predicate.slice,assignment:setter.slice,byte:arg.location.start_offset}
end

def exits(fn)
  return unless Prism::StatementsNode===fn.body && all(fn,Prism::BreakNode).empty?
  last=fn.body.body.last
  returns=all(fn,Prism::ReturnNode)
  if Prism::CallNode===last && last.name==:respond_to && !last.receiver && !last.arguments && Prism::BlockNode===last.block
    return unless returns.empty?
    html,json=last.block.body.body
    return unless last.block.body.body.size==2 && [html,json].all? { Prism::CallNode===_1 && _1.receiver&.slice=="format" && !_1.arguments && Prism::BlockNode===_1.block }
    return unless html.name==:html && json.name==:json && json.block.body.body.one? && json.block.body.slice.start_with?("render json:")
    tail=request_tail(html.block.body.body) or return
    tail.merge(other:"render json normal String; implicit nil; mismatch raises")
  elsif Prism::IfNode===last && !last.subsequent && returns.one? && returns.first.arguments&.slice&.start_with?("redirect_to ")
    tail=request_tail(last.statements.body) or return
    tail.merge(other:"Instrumentation redirect status Integer or nil on skipped guard",outer:last.predicate.slice)
  end
end

root,prefix,saved,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
FileUtils.cp_r(prior,dest)
rows=[]
type="::sf_request_input"
JSON.parse(File.read(prefix+".json")).each do |r|
  next unless r["match"] && r["hosts"]==[r["owner"]] && r["path"].end_with?("_controller.rb")
  path="#{dest}/#{r['file']}"
  next unless File.file?(path)
  text=File.read(path)
  src=File.binread("#{root}/#{r['path']}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  tree=Prism.parse(src).value
  fn=all(tree,Prism::DefNode).find { _1.name_loc.start_offset==r["byte"] }
  pattern=/^(  def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
  if text.scan(pattern).one? && (proof=exits(fn))
    text.sub!(pattern) { "#{$1}#{type}" }
  elsif fn.parameters&.optionals&.one? && Prism::TrueNode===fn.parameters.optionals.first.value
    opt=fn.parameters.optionals.first
    callers=all(tree,Prism::CallNode).select { _1.name==fn.name }
    next unless callers.any? && callers.all? { |c| !c.receiver && c.arguments && c.arguments.arguments.size.between?(1,2) &&
      (c.arguments.arguments.one? || c.arguments.arguments.last.slice=="params[:#{opt.name}]") }
    next unless text.sub!(/^(  private def #{fn.name}: .*\?)untyped #{opt.name}\)/) { "#{$1}#{type} #{opt.name})" }
    proof={sources:callers.map { _1.arguments.slice },default:true}
  else
    next
  end
  next unless ENV["REQUEST"]=="structured"
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  rows<<r.slice("path","owner","name","byte","sha").merge(proof:,type:)
end
unless rows.empty?
  file="#{dest}/request_input.rbs"
  raise if File.exist?(file)
  decl="type sf_request_input = nil | bool | ::Integer | ::Float | ::String | ::ActionController::Parameters | ::Array[::sf_request_input]\n"
  RBS::Parser.parse_signature(decl)
  File.write(file,decl)
end
p rows.map { _1.values_at("owner","name") }
File.write(dest+".json",JSON.pretty_generate({rows:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["only URL encoded or ordinary JSON inputs; no uploads, custom parsers, date conversion or parameter mutation",
    "normal Parameters nested conversion including arrays; assignment returns RHS; standard render and redirect",
    "indexed private callers only; alias is an upper bound on normal values, not a guarantee of successful assignment"]}))
