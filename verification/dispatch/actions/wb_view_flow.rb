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
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","app")
files=IO.popen(["git","-C",root,"ls-files","-z","--","app"], &:read).split("\0")
edges=[]
files.grep(/\.(rb|jbuilder)$/).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && %i[can_edit? editor_of?].include?(n.name)
    arg=n.arguments.arguments.fetch(0)
    edges << [file,n.message_loc.start_line,n.name,arg.type,arg.name]
  end
end
raise edges.inspect unless edges.sort==[
 ["app/helpers/books_helper.rb",3,:editor_of?,:local_variable_read_node,:book],
 ["app/views/books/index.json.jbuilder",3,:can_edit?,:local_variable_read_node,:book],
 ["app/views/books/manifests/show.json.jbuilder",4,:can_edit?,:instance_variable_read_node,:@book]]
helper=File.read(base+"/application_controller/helper_methods.rbs")
%w[signed_in? read_only_token?].each do |name|
  raise unless helper.lines.any? { |l| l.include?("def #{name}:") && l.end_with?(" -> bool\n") }
end
FileUtils.cp_r(base,out)
%w[books_helper user].each do |file|
  path=out+"/"+file+".rbs"
  src=File.read(path)
  name=file=="user" ? "editor_of?" : "can_edit?"
  rows=src.lines.select { |l| l.include?("def #{name}: (untyped book)") }
  raise unless rows.one?
  row=rows.first.dup
  row.sub!("untyped book","::Book book") unless hold.include?("entry")
  if file=="user"
    raise unless row.end_with?(" -> bool\n")
  elsif !hold.include?("mode")
    raise unless row.sub!("} -> untyped","} -> bool")
  end
  updated=src.sub(rows.first){row}
  RBS::Parser.parse_signature(updated)
  File.write(path,updated)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,held:hold,
  entry:["index relation yields Book","manifest BookScoped callback scalar find","unchanged forward to User"],
  mode:["both predicates bool","Current.user User or nil","nil receiver raises","User#editor_of? bool on normal return"],
  assumes:["closed reviewed entries including templates","ordinary helper lookup, callback order and association effects"],
  invalidate:"entry changes withdraw both inputs, predicate or normal return change withdraw result, host lookup changes withdraw both",
  verified:false,rename:false}))
