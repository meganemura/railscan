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
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","db/schema.rb")
deps=%w[db/schema.rb app/models/account.rb app/models/embed_provider.rb].to_h do |file|
  [file,Digest::SHA256.file(File.join(root,file)).hexdigest]
end
doc=File.read(base+"/oauth/client_metadata_document.rbs").lines.grep(/^type document_value =/)
raise unless doc.one? && doc.first.include?("::Array[::document_value] | ::Hash[::String, ::document_value]")
rules={
 resolve:["source","[::String?, ::document_value]",150,%w[db env tuple]],
 build:["entries","::document_value",157,%w[db env parse conversion]],
 normalize_config:["entry","::document_value",171,%w[db env parse array conversion]],
 canonical_path_prefix:["prefix","::document_value",179,%w[db env parse array lookup]]}
tree=Prism.parse_file(root+"/app/models/embed_provider.rb")
raise unless tree.success?
queue=[tree.value]
edges=[]
until queue.empty?
  n=queue.pop
  queue.concat(n.compact_child_nodes)
  next unless Prism::CallNode===n && rules.key?(n.name)
  raise if n.receiver || n.arguments.arguments.size!=1
  edges << [n.name,n.message_loc.start_line]
end
raise unless edges.sort==rules.map { |k,v| [k,v[2]] }.sort
path="/embed_provider.rbs"
src=File.read(base+path)
raise unless src.include?("-> (::Array[::document_value] | nil)")
rules.each do |name,(arg,type,_,keys)|
  next if hold.intersect?(keys)
  old="private def self.#{name}: (untyped #{arg})"
  raise unless src.sub!(old,"private def self.#{name}: (#{type} #{arg})")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+path,src)
File.write(out+".json",JSON.pretty_generate({boot:boot,deps:deps,doc:doc,rules:rules,edges:edges,held:hold,
  assumes:{db:"persisted standard JSON decode or nil, no dirty overwrite",env:"presence of String or nil",
    parse:"standard JSON tree, no additions or custom conversions",array:"Hash yields pair arrays, nil yields empty, scalar singleton",
    lookup:"ordinary string key lookup after Hash guard, absent gives nil"},
  requires:"closed private calls, no nested mutation or overridden dispatch",
  withdraw:"replay dependent rules on source, schema, decoder, alias or conversion changes",
  held_projection:{"conversion"=>"mixed Array conversion overload", "tuple"=>"lost tuple shape at local read"}.slice(*hold),verified:false,rename:false}))
