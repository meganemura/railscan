# frozen_string_literal: true
require "json"
require "digest"
require "rbconfig"

# Derivation-only sensitivity. Keep both stages of checker evidence fixed.
root,full,counter,out,*inputs = ARGV
raise "expected two pairs of checker reports" unless inputs.size == 4
Dir.mkdir(out)
options = %w[all yield short branches writes update_all hosts private each lock guarded tuple array reader_maps]
rows = {}
runs = {}
options.each do |remove|
  dir = File.join(out,remove)
  env = {"REVOKE"=>remove == "all" ? nil : remove,"TRY_FRESH"=>nil,"TRY_NULLABLE"=>nil}
  system(env,RbConfig.ruby,File.join(__dir__,"boot_returns.rb"),root,full,counter,dir,*inputs,
    out:dir+".log",exception:true)
  evidence = JSON.parse(File.read(File.join(dir,"evidence.json")))
  entries = evidence.fetch("evidence")
  signatures = entries.to_h { |e| [e.fetch("key"),e.fetch("after")] }
  raise "ambiguous key" unless signatures.size == entries.size
  if remove == "all"
    entries.each { |e| rows[e["key"]] = e.merge("ablations"=>{}) }
  end
  raise "nonmonotone additions" unless (signatures.keys - rows.keys).empty?
  changed = []
  rows.each do |key,row|
    value = signatures.fetch(key,row["before"])
    next if row["after"] == value
    row["ablations"][remove] = value
    changed << key
  end
  runs[remove] = {changed:,sha:Digest::SHA256.file(File.join(dir,"returns.rbs")).hexdigest}
  puts "#{remove} #{changed.size} #{changed.map(&:last).join(",")}"
end
raise "unexplained edit" if rows.values.any? { _1["ablations"].empty? }
File.write(File.join(out,"matrix.json"),JSON.pretty_generate({
  boot:Digest::SHA256.file(File.join(full,"facts.json")).hexdigest,
  reports:inputs.map { Digest::SHA256.file(_1).hexdigest },
  mode:"conditional; checker inputs held fixed; not composition or independent net gains",
  runs:,rows:rows.values
}))
