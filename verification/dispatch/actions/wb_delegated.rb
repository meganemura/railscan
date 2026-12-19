require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
hosts=%w[page picture section]
inputs={}
paths.grep(%r{^app/.*\.rb$}).each do |path|
  ast=Prism.parse_file(File.join(root,path))
  raise path unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && n.name==:text_preview_of
    raise if n.receiver || inputs.key?(path)
    inputs[path]=[n.location.start_line,n.arguments.arguments.fetch(0).name]
  end
end
raise unless inputs=={"app/models/page.rb"=>[25,:html_preview],"app/models/section.rb"=>[13,:to_s]}
read=->(name){File.read(base+"/"+name+".rbs")}
leaf=read["leaf"]
raise unless leaf.include?("def title: () -> ::String\n") && leaf.include?("def title: () -> ::String?\n")
raise unless read["page"].match?(/def html_preview: .* -> ::String$/) && read["section"].include?("def body: () -> ::String?")
FileUtils.cp_r(base,out)
ledger={}
(hosts+["leafable"]).each do |owner|
  src=read[owner]
  if hosts.include?(owner)
    raise unless src.include?("include ::Leafable\n") && src.include?("def leaf: () -> ::Leaf?\n")
    ledger[owner]={via:["Leafable included delegate:11","leaf","Leaf#title"],
      normal:["record String","unsaved String or nil"],exception:"absent target, ordinary nil without title",
      unresolved:"rest and keyword element types (zero-argument reader)",held:hold.intersect?([owner,"title"])}
    rows=src.lines.grep(/^  def title: .* -> untyped$/)
    raise unless rows.one?
    src=src.sub(rows.first){rows.first.sub(/ -> untyped$/," -> ::String?")} unless ledger[owner][:held]
  else
    raise unless src.include?("def text_preview_of: (untyped html)")
    src=src.sub("(untyped html)","(::String html)") unless hold.include?("preview")
  end
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+owner+".rbs",src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,ledger:ledger,preview:inputs,held:hold,
  assumes:["ordinary included delegate and association lookup","standard string reader and to_s","closed private calls"],
  withdraw:"recheck host on prepend or local override, all title hosts on schema or delegate change, preview on incoming changes",
  verified:false,rename:false}))
