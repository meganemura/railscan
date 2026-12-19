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
rules={
 "redirect_uri_registered?"=>[72,"untyped redirect_uri","::request_value redirect_uri",%w[request]],
 "same_loopback_uri_but_port?"=>[151,"untyped presented","::request_value presented",%w[request forward]],
 "safe_redirect_uri?"=>[188,"untyped redirect_uri","::document_value redirect_uri",%w[json]]}
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && rules.key?(n.name.to_s)
      raise unless n.message_loc.start_line==rules.fetch(n.name.to_s).first
      edges << [file,n.name,n.message_loc.start_line,n.arguments.arguments.map(&:type)]
    end
    false
  end
end
raise unless edges.size==3 && edges.map { _1[1] }.uniq.size==3
raise unless File.read(base+"/sections_controller.rbs").include?("type request_value =") &&
  File.read(base+"/oauth/client_metadata_document.rbs").include?("type document_value =")
path="/oauth/client.rbs"
src=File.read(base+path)
rules.each do |name,(_,from,to,deps)|
  next if hold.intersect?(deps+["all"])
  rows=src.lines.select { _1.include?("def #{name}:") }
  raise unless rows.one? && rows.first.include?(from)
  src=src.sub(rows.first){rows.first.sub(from,to)}
end
unless hold.intersect?(%w[all validated forward])
  raise unless src.sub!("(untyped registered,","(::String registered,")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+path,src)
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,held:hold,rules:rules,
  requires:{request:"closed direct entries and standard request parser, no mutation",forward:"unchanged local forwarding",
    json:"standard decoded JSON at validation entry; no arbitrary in-memory writes",
    validated:"peer ef8e2611 all elements validated, same array and unchanged elements before and during traversal"},
  invalidate:"retract validated bound for bypass, stale row or unknown element write; decoded normal exits independent",
  verified:false,rename:false}))
