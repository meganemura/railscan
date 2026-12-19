# frozen_string_literal: true
require_relative "inventory"
require "open3"
require "rbconfig"

root,base,strings,out = ARGV
Dir.mkdir(out)
def run(file,*args)
  system(RbConfig.ruby,"#{__dir__}/#{file}.rb",*args,exception:true)
end
def read(path)
  JSON.parse(File.read(path))
end
run("joint",root,base,strings,"#{out}/joint")
run("primary",root,"#{strings}/checked/sig","#{out}/keys")
models = read("#{out}/keys/proof.json").fetch("plans")
owners = read("#{root}/.sigfactory/facts.json").fetch("models").map { _1.fetch("name") }
idx = Inventory.index("#{out}/keys/sig")
readers = owners.map do |owner|
  entries = idx.fetch(["::#{owner}",:instance,:id])
  raise unless entries.one? && entries.first.last.overloads.one?
  [owner,entries.first.last.overloads.first.method_type.type.return_type.to_s]
end
body = read("#{out}/joint/joint.json").first
# The observed body must come from the same final RBS as the readers.
slots = Inventory.measure(root,"#{out}/keys/sig").flat_map do |r|
  r.fetch(:types).each_with_index.map { |t,i| [JSON.generate([*r[:key],i]),t] }
end
raise unless slots.size == 136
body.fetch("rows").drop(slots.size).each do |row|
  id = row.fetch("slot").fetch("id")
  owner,name,kind = JSON.parse(id)
  raise unless kind == "external"
  ms = idx.fetch(["::#{owner}",:instance,name.to_sym])
  raise unless ms.one? && ms.first.last.overloads.one?
  slots << [id,ms.first.last.overloads.first.method_type.type.return_type.to_s]
end
raise unless slots == body.fetch("observed")
body["observed"] = slots
bundle = {body:body,owners:owners,models:models.map { {owner:_1["owner"],facts:_1} },readers:readers}
cases = [bundle]
def change(base)
  c = Marshal.load(Marshal.dump(base))
  yield c
  c
end
cases << change(bundle) { _1[:readers].pop }
cases << change(bundle) { _1[:readers].reverse! }
cases << change(bundle) { _1[:models].pop }
cases << change(bundle) { _1[:models].first[:facts]["sourceKey"] = "key" }
cases << change(bundle) { _1[:body]["observed"].pop }
cases << change(bundle) { _1[:readers].first.last.delete_suffix!("?") }
cases << change(bundle) { _1[:owners] << _1[:owners].first }
file = "#{out}/bundle.json"
File.write(file,JSON.generate(cases))
log,status = Open3.capture2("bash","#{__dir__}/joint_lean.sh",file,"bundle")
raise log unless status.success? && JSON.parse(log.lines.last) == [true]+[false]*7
File.write("#{out}/audit.log",log)
puts log.lines.last
