require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"app/models/page.rb"=>"4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde",
      "lib/rails_ext/action_text_has_markdown.rb"=>"98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc",
      "lib/rails_ext/action_text_markdown.rb"=>"e788e56970549cd7c45349e1c87cdccb95ca7459f07dc99ba13157ed13060293",
      "config/initializers/markdown.rb"=>"071d7d254b414ab181365fa6a3c7f6ed452630450d1299962c86b10ab313aeb9",
      "lib/markdown_renderer.rb"=>"d184acf52ca069889ad8fa1ec674d470bb03ef7b60941a653cfd6ebbd4998bbe"}
pins.each{|f,h|pin("#{app}/#{f}",h)}
writers=[]
Dir.glob("#{app}/{app,lib,config}/**/*.rb").each do |file|
  tree=Prism.parse_file(file)
  raise file unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && [:renderer=,:preview_renderer=].include?(n.name)
    writers<<[file.delete_prefix("#{app}/"),n.name,n.arguments.arguments.first.type]
  end
end
raise writers.inspect unless writers==[["config/initializers/markdown.rb",:renderer=,:lambda_node]]
a=JSON.parse(pin("#{prior}/decoded.json","16a299a7cd287d1ba56bb60a7131c698cf0bc6e1bb910c9a992d942a91832d44"))
e,d=JSON.parse(pin("#{prior}/certificate.json","df032af3937f7b106769c2b4e6e03c057100a84bdf83f6e37a108c3782037bab"))
raise unless e==d
engine=a.fetch(446).fetch("type")
raise unless engine=="::Redcarpet::Markdown"
factory="^() -> #{engine}"
either="(#{engine} | #{factory})"
md="::ActionText::Markdown"
page=RBS::Parser.parse_signature(File.read("#{prior}/sig/page.rbs")).last.first
{markdown_body:md+"?",build_markdown_body:md}.each do |name,type|
  ms=page.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name==name && m.kind==:instance}
  raise unless ms.one? && ms.first.overloads.map{|m|m.method_type.type.return_type.to_s}==[type]
end
log,ok=Open3.capture2e("lean",File.join(__dir__,"Renderer.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
premises={1001=>"ordinary cattr/mattr defaults via class variable, shared storage and RHS writer after boot",
  1002=>"complete write set, no mass assignment, reflective, subclass or extension writes",
  1003=>"try(:call) falls back to engine, render returns String, html_safe returns String subtype",
  1004=>"has_markdown(:body) expansion, optional association or successful builder, present? boolean"}
rules={777=>[engine,1001,1002],788=>[engine,1001,1002],
  42=>[factory,448,1002],41=>[factory,42,1001],
  36=>[either,42,1001,1002],40=>[either,42,1001,1002],39=>["::String",36,1003],
  768=>[md,1004],771=>["bool",1004]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,premises:premises,rules:rules,writers:writers,
  withdrawal:"drop on changed APIs, generated definitions or writers; source lowering manual"}))
apply_overlay(prior,out,a,e,d,rules)
