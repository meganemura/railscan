require_relative "forward_catalog"
app,base,out=ARGV
pin("#{app}/Gemfile.lock","b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c")
path="#{app}/app/models/html_scrubber.rb"
source=pin(path,"27ff4884f8494ca26bd2970033dfbc56096e118d23d3d4b7b8f57f0bbb02ae84")
gem "loofah","2.25.3"
gem "rails-html-sanitizer","1.7.2"
require "rails-html-sanitizer"
require File.expand_path(path)
m=HtmlScrubber.instance_method(:scrub)
parent=m.super_method
raise unless parent.owner==Rails::HTML::PermitScrubber && parent.source_location.last==66
super_src=pin(parent.source_location.first,"c072ce989ec18761dfb0f0b45efd92637469a8d60ede9a817faae1713571cd43")
file=Loofah::Scrubber.instance_method(:scrub).source_location.first
tokens=pin(file,"e5868c01aa4742914b9615fc19a575184fd7a1a8ed947c690c528f62895f2d78")
keys=%w[STOP CONTINUE]
objects=keys.map do |k|
  raise unless tokens.lines.map(&:strip).include?("#{k} = Object.new.freeze")
  raise unless HtmlScrubber.const_source_location(k).first==file
  obj=Loofah::Scrubber.const_get(k,false)
  raise unless obj.instance_of?(Object) && obj.frozen? && HtmlScrubber.const_get(k).equal?(obj)
  obj
end
raise if objects.first.equal?(objects.last)
def walk(x)
  ns=[x]
  ns.each{|n|ns.concat(n.compact_child_nodes)}
end
def method_at(source,line)
  tree=Prism.parse(source)
  raise unless tree.success?
  walk(tree.value).find{|x|Prism::DefNode===x && x.name==:scrub && x.location.start_line==line}
end
fn=method_at(source,39)
tap=fn.body.body.first
raise unless fn.body.body.one? && tap.name==:tap && Prism::ForwardingSuperNode===tap.receiver &&
  tap.block.body.slice=="remove_foreign_actions(node) if node.element?"
def lower(xs,rest=nil)
  xs.reverse_each do |n|
    case n
    when Prism::ReturnNode
      raise unless n.arguments.arguments.one?
      rest=lower(n.arguments.arguments)
    when Prism::ConstantReadNode
      raise if rest || !n.slice.match?(/\A[A-Z_]+\z/)
      rest=".exit #{n.slice.to_json}"
    when Prism::IfNode,Prism::UnlessNode
      raise if !rest || (Prism::IfNode===n ? n.subsequent : n.else_clause)
      arms=[lower(n.statements.body,rest),rest]
      arms.reverse! if Prism::UnlessNode===n
      rest=".branch (#{arms[0]}) (#{arms[1]})"
    when Prism::CallNode,Prism::LocalVariableWriteNode
      raise unless rest
      rest=".effect (#{rest})"
    else raise n.type.to_s
    end
  end
  rest
end
body=method_at(super_src,66).body
raise unless walk(body).grep(Prism::ReturnNode).size==3
ir=lower(body.body)
proof=File.read("#{__dir__}/TokenReturn.lean")
proof<< <<~LEAN
  open TokenReturn
  def scrub : Code := #{ir}
  theorem exits (x) (h : x ∈ outputs scrub) : x = "STOP" ∨ x = "CONTINUE" := by
    simp [scrub,outputs] at h
    grind
  example : ¬ (∀ x ∈ outputs (.branch scrub (.exit "OTHER")), x = "STOP" ∨ x = "CONTINUE") := by
    intro h
    have bad := h "OTHER" (by simp [outputs])
    simp at bad
  #print axioms exits
LEAN
Dir.mkdir(out)
File.write("#{out}/Check.lean",proof)
abort unless system("lean","#{out}/Check.lean")
s=HtmlScrubber.new
observed=["<p>x</p>","<foobar>y</foobar>","hello"].map do |x|
  v=s.scrub(Loofah.fragment(x).children.first)
  keys.fetch(objects.index{|o|o.equal?(v)})
end
raise unless observed==%w[CONTINUE STOP CONTINUE]
File.write("#{out}/exit.json",JSON.generate({line:338,ir:ir,nominal:"::Object",
  exact:keys.map{|k|"::Loofah::Scrubber::"+k},observed:observed,credit:false}))
expected,decoded=JSON.parse(pin("#{base}/certificate.json","350d3e7e6327a9a9421c21df30779a16d5c599338c299d148b89ec5640fdc06e"))
raise unless expected==decoded
FileUtils.cp_r("#{base}/sig",out)
constants="#{out}/sig/loofah/scrubber.rbs"
text=File.read(constants)
keys.each{|k|raise unless text.sub!("  #{k}: untyped\n","  #{k}: ::Object\n")}
File.write(constants,text)
decl=RBS::Parser.parse_signature(text).last.find{|d|d.name.to_s=="::Loofah::Scrubber"}
cs=decl.members.grep(RBS::AST::Declarations::Constant)
keys.each{|k|raise unless cs.one?{|c|c.name.to_s==k && c.type.to_s=="::Object"}}
tag="normal_identity "+keys.map{|k|"::Loofah::Scrubber::"+k}.join(" ")
%w[html_scrubber.rbs rails/html/permit_scrubber.rbs].each do |rel|
  f="#{out}/sig/#{rel}"
  lines=File.readlines(f)
  ix=lines.each_index.select{|i|lines[i].start_with?("  def scrub: ")}
  raise unless ix.one? && lines[ix.first].sub!(/ -> untyped$/," -> ::Object")
  lines.insert(ix.first,"  %a{#{tag}}\n")
  File.write(f,lines.join)
  all=RBS::Parser.parse_signature(lines.join).last.flat_map(&:members)
  hit=all.grep(RBS::AST::Members::MethodDefinition).select{|x|x.name==:scrub}
  raise unless hit.one? && hit.first.annotations.map(&:string)==[tag] &&
    hit.first.overloads.first.method_type.type.return_type.to_s=="::Object"
  next unless rel=="html_scrubber.rbs"
  [expected,decoded].each_with_index do |ledger,i|
    es=ledger.select{|e|JSON.parse(e["key"])==[rel,"::HtmlScrubber","false","scrub"]}
    raise unless es.one?
    e=es.first
    e["branches"]=i.zero? ? e["branches"].map{|s|s.sub(/ -> untyped$/," -> ::Object")} : branches(hit.first)
  end
end
raise unless expected==decoded
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
def layout(refs,ty,pairs)
  ps=pairs.map{|k,t|"(#{k.to_json},#{t.to_json})"}.join(",")
  "⟨#{refs.to_json},#{ty.to_json},[#{ps}]⟩"
end
pairs=keys.map{|k|[k,cs.find{|c|c.name.to_s==k}.type.to_s]}
%w[html_scrubber.rbs rails/html/permit_scrubber.rbs].each do |rel|
  members=RBS::Parser.parse_signature(File.read("#{out}/sig/#{rel}")).last.flat_map(&:members)
  method=members.grep(RBS::AST::Members::MethodDefinition).find{|mm|mm.name==:scrub}
  refs=method.annotations.first.string.split.drop(1)
  result=method.overloads.first.method_type.type.return_type.to_s
  proof<<"example : (#{layout(refs,result,pairs)} : Layout) = contract := by decide\n"
  [[refs.drop(1),result,pairs],[refs,"::String",pairs],[refs,result,pairs.drop(1)]].each do |r,t,ps|
    proof<<"example : (#{layout(r,t,ps)} : Layout) ≠ contract := by decide\n"
  end
end
File.write("#{out}/Read.lean",proof)
abort unless system("lean","#{out}/Read.lean")
