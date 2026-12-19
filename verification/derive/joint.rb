# frozen_string_literal: true
require_relative "inventory"
require "open3"

root,base,strings,out = ARGV
Dir.mkdir(out)
def read(file)
  JSON.parse(File.read(file))
end
def digest(file)
  Digest::SHA256.file(file).hexdigest
end
def hashes(dir)
  Dir.glob("**/*.rbs",base:dir).sort.to_h { [_1,digest("#{dir}/#{_1}")] }
end
def certificate(root,base,view)
  manifest = read("#{base}/manifest.json")
  proof = read("#{view}/evidence.json")
  raise unless digest("#{base}/manifest.json") == proof.fetch("source_manifest")
  raise unless manifest.fetch("outputs") == hashes("#{base}/sig")
  raise unless proof.fetch("outputs") == hashes("#{view}/sig")
  raise unless digest("#{root}/.sigfactory/facts.json") == manifest.fetch("facts")
  raise unless digest("#{root}/test/support/receipt_printer.rb") == manifest.fetch("printer")
  batch = read("#{base}/batch.json").first
  slots = batch.fetch("slots")
  rows = Inventory.measure(root,"#{view}/sig")
  by_id = {}
  claims = proof.fetch("normal_results").to_h { [_1.fetch("key"),_1] }
  raise unless claims.size == proof.fetch("normal_results").size
  actual = rows.flat_map do |r|
    raise unless r.fetch(:sha) == manifest.fetch("sources").fetch(r[:path])
    types = r.fetch(:types)
    claim = claims.delete(JSON.parse(JSON.generate(r[:key])))
    if claim
      raise unless claim.values_at("path","site","sha") == r.values_at(:path,:site,:sha)
      id = JSON.generate([*r[:key],types.size-1])
      by_id[id] = {id:id,parts:claim.fetch("parts"),active:true}
    end
    types.each_with_index.map { |t,i| [JSON.generate([*r[:key],i]),t] }
  end
  raise unless claims.empty? && actual.size == 136
  idx = Inventory.index("#{view}/sig")
  slots.drop(actual.size).each do |s|
    owner,name,kind = JSON.parse(s.fetch("id"))
    raise unless kind == "external"
    ms = idx.fetch(["::#{owner}",:instance,name.to_sym])
    raise unless ms.one? && ms.first.last.overloads.one?
    actual << [s["id"],ms.first.last.overloads.first.method_type.type.return_type.to_s]
  end
  joined = slots.map { |s| {slot:s,fragment:by_id.delete(s["id"])} }
  raise unless by_id.empty? && actual.size == 139
  {rows:joined,observed:actual}
end
def mutate(cert)
  copy = Marshal.load(Marshal.dump(cert))
  yield copy[:rows],copy[:observed]
  copy
end
stages = %w[checked lostOrder lostslot lostcents lostcast lostdeserialize lostungrouped]
cases = stages.map { certificate(root,"#{base}/#{_1}","#{strings}/#{_1}") }
expected = [true]*cases.size
both,one = cases
i = both[:rows].index { _1[:slot]["rule"] == "summary" && _1[:fragment] } or raise
j = both[:rows].index { _1[:slot]["rule"] == "delegate" } or raise
other = both[:rows].find { JSON.parse(_1[:slot]["id"])[2] == "summary" && _1[:slot]["rule"] == "import" } or raise
# Drop the independent input. With only the primary path, String is valid.
cases << mutate(both) { |r,_| r[i][:fragment][:active] = false }
# Both grounds lost. Only a hole can be accepted.
cases << mutate(one) { |r,o| r[i][:fragment][:active] = false; o[i][1] = "untyped" }
expected += [true,true]
cases << mutate(one) { |r,_| r[i][:fragment][:active] = false }
cases << mutate(one) { |r,_| r[i][:fragment][:id] = other[:slot]["id"] }
cases << mutate(one) { |r,_| r[i][:fragment][:parts] = ["return"] }
cases << mutate(both) { |r,_| r[i][:slot]["paths"].pop }
cases << mutate(both) { |_,o| o.delete_at(i) }
cases << mutate(both) { |r,o| r << r[i]; o << o[i] }
# Contradict the delegated Money? result with an eligible String claim.
cases << mutate(both) { |r,_| r[j][:fragment] = {id:r[j][:slot]["id"],active:true,parts:["literal"]} }
cases << mutate(cases.last) { |_,o| o[j][1] = "::String" }
expected += [false]*8
file = "#{out}/joint.json"
File.write(file,JSON.generate(cases))
log,status = Open3.capture2("bash","#{__dir__}/joint_lean.sh",file)
raise log unless status.success? && JSON.parse(log.lines.last) == expected
File.write("#{out}/audit.log",log)
puts log.lines.last
