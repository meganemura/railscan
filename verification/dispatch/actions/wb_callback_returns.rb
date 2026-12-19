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
revision="439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7"
raise unless File.read(root+"/Gemfile.lock").include?("revision: #{revision}")
source=Digest::SHA256.file(ARGV.fetch(4)).hexdigest
raise unless source=="f25016ada10b1f9b0e55b5a896bb44289dcc8ab3aed3415c4d1ab1d3c5406d6b"
tree=Prism.parse_file(root+"/app/controllers/concerns/authentication.rb")
raise unless tree.success?
expected={allow_read_only_token_access: :skip_before_action,
  allow_unauthenticated_access: :before_action, require_unauthenticated_access: :before_action}
q=[tree.value]
edges={}
until q.empty?
  n=q.pop
  q.concat(n.compact_child_nodes)
  next unless Prism::DefNode===n && expected.key?(n.name)
  raise if edges.key?(n.name) || n.receiver
  body=n.body.body
  raise unless body.all?{|stmt| Prism::CallNode===stmt && !stmt.receiver && !stmt.block}
  call=body.last
  raise unless call.name==expected[n.name]
  args=call.arguments.arguments
  raise unless args.size==2 && Prism::SymbolNode===args.first && args.last.slice=="**options"
  edges[n.name]=[call.name,call.location.start_offset]
end
raise unless edges.size==3
FileUtils.cp_r(base,out)
file=out+"/authentication/class_methods.rbs"
rbs=File.read(file)
edges.each do |name,(target,_)|
  next if hold.intersect?([target.to_s,"insert"])
  raise unless rbs.sub!(/def #{name}: .*$/){|s| s.sub("} -> untyped","} -> ::Array[::Symbol]") or raise}
end
RBS::Parser.parse_signature(rbs)
File.write(file,rbs)
file=out+"/active_storage_authorization.rbs"
rbs=File.read(file)
raise unless rbs.sub!("owning_books_of: (::ActiveStorage::Blob blob","owning_books_of: (::ActiveStorage::Blob? blob")
RBS::Parser.parse_signature(rbs)
File.write(file,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,revision:,source:,edges:,hold:,verified:false,rename:false,
  requires:["stable callback dispatch and insert helper","option extraction leaves one symbol","no block forwarded, normalization and registration preserve array; each returns receiver","recursive association Blob or nil, nil passed to where"],
  invalidate:"regenerate on tree boot or gem change; HOLD=insert or individual target; supersedes prior non-null variant premise"}))
