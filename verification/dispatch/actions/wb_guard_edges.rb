require "json"
require "digest"
require "fileutils"
require "prism"
require "rbs"
root,full,base,out=ARGV
raise if File.exist?(out)
facts=File.read(full+"/facts.json")
pins={"oauth/client"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890",
      "embed_provider"=>"8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"}
# Each use needs a domain for its actual argument. Retain all incoming sites.
contracts={
 "oauth/client"=>{200=>[:loopback?,"URI.parse"],212=>[:loopback?,"URI.parse"]},
 "embed_provider"=>{222=>[:path_allowed?,"uri.path is String or nil"],246=>[:traversal?,"nonblank String after short circuit"]}
}
edges=[]
pins.each do |file,sha|
  path="app/models/#{file}.rb"
  src=File.read(root+"/"+path)
  raise unless Digest::SHA256.hexdigest(src)==sha && JSON.parse(facts)["inputs"]["files"][path]==sha
  nodes=[Prism.parse(src).value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  expected=contracts.fetch(file)
  calls=nodes.grep(Prism::CallNode).select { |c| expected.values.map(&:first).include?(c.name) }
  raise unless calls.size==expected.size
  calls.each do |c|
    line=c.location.start_line
    name,domain=expected.fetch(line)
    raise unless name==c.name && !c.receiver && c.arguments.arguments.one?
    edges << {file:,line:,column:c.location.start_column,target:name,actual:c.arguments.slice,domain:}
  end
end
oauth,embed=pins.keys
loop_ids=[pins[oauth],"closed loopback? entries","URI.parse","standard scheme and hostname","Object#in?"]
paths=[pins[embed],"uri.path is String or nil","closed path helpers","String#blank?","String#split","Array#include?","String#match?"]
allowed=[pins[embed],"uri.path is String or nil","closed path helpers","String#blank?"]+["String#==","String#start_with?"]
optional=["guard false: implicit nil","invalid URI: false","guard true: boolean"]
plans={
 "loopback?"=>[oauth,"bool",loop_ids],
 "safe_redirect_uri?"=>[oauth,"bool?",loop_ids+["private_use_scheme? bool","URI readers","present?"]],
 "same_loopback_uri_but_port?"=>[oauth,"bool?",loop_ids+["all_but_port Array","Array#=="]],
 "redirect_uri_registered?"=>[oauth,"bool",[pins[oauth],"redirect_uris stable Array","Array#include?","Enumerable#any?"]],
 "traversal?"=>[embed,"bool",paths],
 "path_allowed?"=>[embed,"bool",allowed],
 "allows?"=>[embed,"bool",allowed+["initialized hosts Array"]]
}
changes=plans.reject { |k,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(file,type,_)|
  path=out+"/"+file+".rbs"
  text=File.read(path)
  defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    .select { _1.kind==:instance && _1.name.to_s==name }
  raise name unless defs.one? && defs.first.overloads.one?
  loc=defs.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]=type
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write(out+".json",JSON.pretty_generate({boot:Digest::SHA256.hexdigest(facts),edges:,plans:,changes:,optional:,verified:false,rename:false,
 assumes:["ordinary Ruby/Rails predicates and URI objects, no overrides or reflective private entries","closed domain of actual arguments as recorded; normal exits only"]}))
p changes.keys
