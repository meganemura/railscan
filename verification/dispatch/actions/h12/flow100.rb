require "prism"
require "digest"
require "json"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
report = "#{root}/actor98.json"
proof = []
records = []
JSON.parse(File.read(report)).fetch("files").each do |f|
  path = f["path"]
  next unless path.start_with?("app/controllers/") && f["kind"]=="ruby"
  src = File.read("#{root}/#{path}")
  calls = f["calls"].group_by { |c| c["start"].values_at("line","column") }
  lines = []
  tree = Prism.parse(src)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    next false unless Prism::DefNode === n && Prism::StatementsNode === n.body
    available = {}
    n.body.body.each do |stmt|
      write = Prism::InstanceVariableWriteNode === stmt
      value = write ? stmt.value : stmt
      if Prism::CallNode === value && Prism::InstanceVariableReadNode === value.receiver
        read = value.receiver
        fact = available[read.name]
        matches = Array(calls[[value.location.start_line,value.location.start_column]]).select { |c| c["method_name"]==value.name.to_s }
        if fact && matches.one? && matches.first["receiver_type"]=="untyped"
          deps = ["exact_finder","single_path_id","no_intervening_write","#{path}##{n.name}","#{fact[:type]}.find"]
          proof << fact.merge(path:,method:n.name,read:read.location.start_offset,send:value.name,deps:,pin:Digest::SHA256.hexdigest(src))
          lines << [read.location.start_offset,read.name,fact[:type]].join("\t") unless held.intersect?(deps)
        end
      end
      available.clear unless Prism::CallNode === value
      next unless write
      available.delete(stmt.name)
      next unless Prism::CallNode === value && value.name==:find && Prism::ConstantReadNode === value.receiver
      owner = "::#{value.receiver.slice}"
      matches = Array(calls[[value.location.start_line,value.location.start_column]]).select { |c| c["method_name"]=="find" }
      next unless matches.one?
      c = matches.first
      next unless c["return_type"]==owner && c["receiver_type"]=="singleton(#{owner})" && c["arguments"].map { |a| a["type"] }==["::String"]
      available[stmt.name] = {type:owner,write:stmt.location.start_offset,decl:c["method_decls"]}
    end
    false
  end
  records << [path,*lines].join("\n")+"\n\n"+src unless lines.empty?
end
File.write("#{root}/flow100-proof.json",JSON.pretty_generate({proof:,held:,report:Digest::SHA256.file(report).hexdigest}))
File.write("#{root}/flow.tsv",records.join("\0"))
File.write("#{root}/preflow.tsv",File.read("tmp/pre-flow100.tsv"))
p proof.map { |r| [r[:type],r[:method],r[:send]] }
ARGV.replace([root,"preflow","flow"])
load File.join(__dir__,"merge_sites.rb")
