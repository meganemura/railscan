require "json"
require "fileutils"
require "prism"
require "rbs"
require "digest"
root,full,counter,base,out=ARGV
raise if File.exist?(out)
rows=JSON.parse(File.read(counter)).select { _1["after"]=="unknown_return" }
raise unless rows.size==77
names=rows.map { _1["key"].last }
sites=names.to_h { [_1,[]] }
inputs={}
Dir.glob("app/**/*.{rb,erb}",base:root).sort.each do |path|
  text=File.read(root+"/"+path)
  inputs[path]=Digest::SHA256.hexdigest(text)
  if path.end_with?(".erb")
    text.lines.each_with_index do |line,i|
      names.uniq.each { |n| sites[n]<<[path,i+1,"template token"] if line.match?(/(?<!\w)#{Regexp.escape(n)}(?!\w)/) }
    end
    next
  end
  tree=Prism.parse(text)
  raise path unless tree.success?
  nodes=[tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.grep(Prism::CallNode).each do |n|
    sites[n.name.to_s]&.push([path,n.location.start_line,n.receiver&.slice,n.arguments&.slice])
  end
end
groups=rows.map do |r|
  calls=sites.fetch(r["key"].last)
  calls.empty? ? "no lexical hit" : calls.any? { _1.first.end_with?(".erb") } ? "includes template" : "Ruby only"
end.tally
p groups
facts=JSON.parse(File.read(full+"/facts.json"))
pins=%w[book/accessable access current user book user/role].zip(%w[
918b58c693d88d65a0d9672711d044760264668965ecd52c78ea0fb0baa21515
ab89a3f58ee0cee17cba991f0b0b3cd086bf4ebf8d37d5d238c45a745f57aa05
738f5d86e44477aa7930fd5abe04e3681b5d286f7f69c4075420e2e139c28593
32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3
d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329
dc275166c19a15444938fe90c21cc2dd6b661e2d2a9bb6a5282f7ed88c75266a]).to_h
pins.each do |k,d|
  path="app/models/#{k}.rb"
  raise unless inputs.fetch(path)==d && facts["inputs"]["files"][path]==d
end
{"Access"=>"editor?","User"=>"administrator?"}.each do |host,name|
  m=facts["models"].find { _1["name"]==host }
  raise unless m["generated_methods"].one? { _1["name"]==name && !_1["singleton"] && _1["parameters"]==[] }
end
common=["Current.user: User?","Book:lookup","stable host"]
relation=common+["User#books","Book.published","Relation#or","Relation#distinct"]
type="::Book::ActiveRecord_Relation"
plans={
 "editable?"=>["book/accessable","bool?",common+["explicit editable? user: User?","access_for: Access?","Access#editor?","User#administrator?"]],
 "accessable_or_published_books"=>["book/accessable/class_methods",type,relation+["explicit helper user: User?"]],
 "accessable_or_published"=>["book/accessable/class_methods",type,relation+["helper rereads Current.user","nil.books raises"]]
}
changes=plans.reject { |k,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(file,ret,_)|
  [file,"book"].each do |target|
    path=out+"/"+target+".rbs"
    text=File.read(path)
    defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name }
    raise if defs.empty?
    defs.map { _1.overloads.fetch(0).method_type.type.return_type.location }.sort_by(&:start_pos).reverse_each do |loc|
      raise unless loc.source=="untyped"
      text[loc.start_pos...loc.end_pos]=ret
    end
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
File.write(out+".json",JSON.pretty_generate({groups:,sites:,inputs:,plans:,changes:,boot:Digest::SHA256.file(full+"/facts.json").hexdigest,
 verified:false,rename:false,assumes:["lexical index is not reachability","stable ordinary Rails contracts and host dispatch","user domain assumptions explicit; normal returns only"]}))
p changes.keys
