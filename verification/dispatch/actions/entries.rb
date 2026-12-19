require "prism"
require "json"
require "digest"
root,out,fact_path,peer_path = ARGV
facts = JSON.parse(File.read(fact_path))
peer = JSON.parse(File.read(peer_path))
graph = JSON.parse(File.read("#{out}/continuation.json"))
index = graph.fetch("index")
jobs = graph["jobs"].select { _1["reached"] }.to_h { [_1["owner"],_1] }
jobs.each_value do |job|
  job["order"] = job["chain"].reverse.flat_map do |name|
    info = index.fetch(name)
    file,sha = info["source"]
    ns = facts["namespaces"].find { _1["name"] == name }
    raise unless ns["superclass"] == info["parent"] && ns["prepends"].empty? &&
      facts.dig("inputs","files",file) == sha && Digest::SHA256.file("#{root}/#{file}").hexdigest == sha
    info["stages"].map { [name,_1] }
  end
end

def walk(n,stack,&block)
  yield n,stack
  n.compact_child_nodes.each { walk(_1,stack+[n],&block) }
end

entries = []
Dir.glob("#{root}/{app/**/*.rb,lib/tasks/**/*.rake}").sort.each do |path|
  src = File.binread(path)
  tree = Prism.parse(src)
  raise path unless tree.success?
  walk(tree.value,[]) do |n,stack|
    next unless Prism::CallNode === n && [:perform_later,:perform_now].include?(n.name) &&
      Prism::ConstantReadNode === n.receiver && (job = jobs[n.receiver.slice])
    input = n.arguments.arguments.first
    model = job["reached"]["integer_hit"]
    meta = facts["models"].find { _1["name"] == model }
    pk = meta["attributes"].find { _1["name"] == meta["primary_key"] }
    guard = job["order"].first.last
    origin = stack.reverse.find { Prism::CallNode === _1 && _1.name == :find_each }
    arg = nil
    if Prism::SelfNode === input && stack.reverse.find { Prism::ClassNode === _1 }&.constant_path&.slice == model
      arg = model
    elsif origin && origin.receiver.slice.start_with?(model+".")
      var = origin.block.parameters.parameters.requireds.first.name
      arg = model if input.slice == var.to_s
      arg = "Integer" if input.slice == "#{var}.id" && pk["reads"] == "::Integer" && !pk["null"]
    end
    raise unless peer[model]["sha"] == facts["inputs"]["files"][meta["path"]] &&
      peer[model]["methods"]["self.find"]["original"] == "find"
    entries << {file:path.delete_prefix(root+"/"),sha:Digest::SHA256.hexdigest(src),byte:n.message_loc.start_offset,
      line:n.location.start_line,owner:job["owner"],origin:origin&.receiver&.slice,input:arg,
      transform:arg == "Integer" ? "scalar find or exception" : "pass through after deserialization",
      observation:guard["guard"],order:job["order"],find:peer[model]["methods"]["self.find"],
      conditional:arg && model,after_unindexed_callback:"untyped"}
  end
end
p entries.map { _1.values_at(:owner,:line,:input,:conditional) }
File.write("#{out}/entries.json",JSON.pretty_generate({entries:,jobs:,accepted:false,
  assumptions:graph["premises"] + ["standard persisted find_each rows, no rebind, correct id projection","normal serialization and restoration","inherited around callbacks outside child wrappers"],
  missing:"direct perform, external and dynamically named inputs remain open"}))
