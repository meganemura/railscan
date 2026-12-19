# frozen_string_literal: true
require "digest"
require "fileutils"
require "tmpdir"
require "json"

# Research projection using the Integrator's exact counter. Do not compose stages.
counter,full,patch,ledger,out = ARGV
require File.expand_path(counter)
bytes = File.binread(File.join(full,"facts.json"))
evidence = JSON.parse(File.read(ledger))
raise "boot mismatch" unless evidence.fetch("boot") == Digest::SHA256.hexdigest(bytes)
facts = JSON.parse(bytes)
root = File.join(full,"sig/sigfactory")
Dir.mktmpdir do |dir|
  FileUtils.cp_r(root+"/.",dir)
  FileUtils.cp_r(patch+"/.",dir)
  runs = [root,dir].map do |src|
    table,nested = SigCount.slots(facts,src)
    methods = SigCount.methods(src)
    slots = {}
    table.each do |key,entry|
      signature = methods[key]
      slots[key+["return"]] = [!!entry["result"],signature&.fetch("result")&.to_s]
      entry["params"].each do |name,typed|
        raise "slot collision" if name == "return"
        slots[key+[name]] = [!!typed,signature&.dig("params",name)&.to_s]
      end
    end
    summary = Derived.summary(table)
    p [summary,nested.size]
    {summary:,nested:,slots:}
  end
  before,after = runs.map { _1[:slots] }
  raise "denominator change" unless before.keys == after.keys
  keys = evidence.fetch("evidence").map { |e| owner,k,n=e.fetch("key"); ["::"+owner,k=="singleton",n] }
  delta = before.filter_map do |key,old|
    now = after.fetch(key)
    next if old == now
    raise "untracked change" unless keys.include?(key.take(3))
    {key:,old:,now:,kind:old.first == now.first ? "type_change" : now.first ? "gain" : "loss"}
  end
  absent = keys - before.keys.map { _1.take(3) }
  p [delta.map { _1[:kind] }.tally,absent]
  File.write(out,JSON.pretty_generate({boot:evidence.fetch("boot"),counter:Digest::SHA256.file(counter).hexdigest,
    runs:runs.map { _1.except(:slots) },delta:,absent:}))
end
