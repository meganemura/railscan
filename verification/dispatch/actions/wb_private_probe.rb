require "active_support"
require "active_support/concern"
require "active_support/core_ext/object/blank"
require "prism"
require "json"
require "digest"
root,proof=ARGV
edges=JSON.parse(File.read(proof))["edges"]
path=root+"/"+edges.first["site"].first
src=File.read(path)
raise unless Digest::SHA256.hexdigest(src)=="c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47"
# Only the pinned class_methods declarations; no application boot.
mod=Module.new
mod.extend(ActiveSupport::Concern)
nodes=Prism.parse(src).value.statements.body.first.body.body
nodes.grep(Prism::CallNode).select { _1.name==:class_methods }.each do |n|
  mod.module_eval(n.slice,path,n.location.start_line)
end
host=Class.new
host.include(mod)
target=mod.const_get(:ClassMethods,false)
names=edges.map { _1["site"].last.to_sym }
names.each do |name|
  raise unless host.singleton_class.private_method_defined?(name) && host.method(name).owner==target
  raise if host.respond_to?(name)
end
inputs=[nil,"","  ","words here","a-b",123]
results=inputs.map { host.sanitize_query_syntax(_1) }
raise unless results.all? { _1.nil? || String===_1 } && results.include?(nil)
shadow=Module.new
shadow.define_method(names.last) { |_| :changed }
shadow.send(:private,names.last)
host.singleton_class.prepend(shadow)
raise unless host.sanitize_query_syntax("a")==:changed && host.method(names.first).owner==target
p [names,results,:shadowed]
