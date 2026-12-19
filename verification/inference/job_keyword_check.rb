# frozen_string_literal: true
require "json"
raise unless ARGV.size == 4
runs = ARGV.each_slice(2).map do |paths|
  old,trial = paths.map { JSON.parse(File.read(_1)).fetch("stable") }
  raise unless trial.map { _1["mode"] } == %w[normal unknown-label unknown-switch unknown restored]
  trial.map do |snapshot|
    mode = snapshot["mode"]
    baseline = old.find { _1["mode"] == mode } || old.first
    domains = snapshot.fetch("previous")
    baseline.fetch("previous").each do |key,types|
      raise unless domains.fetch(key).size == types.size
      types.zip(domains.fetch(key)).each { |prev,t| raise unless prev == "untyped" || prev == t }
    end
    raise unless snapshot.fetch("notes") == baseline.fetch("notes")
    typed = ->(s) { s["positions"].select { _1[1] == "typed" }.map(&:first).tally }
    raise unless snapshot["positions"].map(&:first).tally == baseline["positions"].map(&:first).tally
    actual = typed.call(snapshot)
    raise if typed.call(baseline).any? { |site,n| actual.fetch(site,0) < n }
    p [mode,domains.values.flatten.count { _1 != "untyped" },actual.values.sum,snapshot["positions"].size,snapshot["notes"].size]
    domains
  end
end
raise unless runs.uniq.one?
regular,label,switch,unknown,restored = runs.first
raise unless regular == restored
types = regular.fetch("::BatchJob")
raise unless types == ["::Customer","::String","untyped","bool","::Array[::Order::Id] | ::String"]
raise unless label.fetch("::BatchJob") == ["::Customer","untyped","untyped","bool","untyped"]
raise unless switch.fetch("::BatchJob") == types.dup.tap { _1[3] = "untyped" }
raise unless unknown.fetch("::BatchJob") == Array.new(5,"untyped")
