# frozen_string_literal: true
require "json"
raise unless ARGV.size == 4
outcomes = ARGV.each_slice(2).map do |paths|
  control,trial = paths.map { JSON.parse(File.read(_1)).fetch("stable") }
  raise unless trial.map { _1["mode"] } == %w[normal unknown restored]
  control.zip(trial).map do |left,right|
    previous,current = [left,right].map { _1.fetch("previous") }
    raise unless previous.keys == current.keys
    previous.each do |key,slots|
      slots.zip(current.fetch(key)).each { |a,b| raise if a != "untyped" && a != b }
    end
    raise unless left.fetch("notes") == right.fetch("notes")
    all = ->(r) { r.fetch("positions").map(&:first).tally }
    typed = ->(r) { r.fetch("positions").select { _1[1] == "typed" }.map(&:first).tally }
    raise unless all.call(left) == all.call(right)
    retained = typed.call(right)
    raise unless typed.call(left).all? { |p,n| retained.fetch(p,0) >= n }
    count = ->(r) { r.values.flatten.count { _1 != "untyped" } }
    p [right["mode"],count.call(previous),count.call(current),retained.values.sum,all.call(right).values.sum,right["notes"].size]
    current
  end
end
raise unless outcomes.uniq.one?
normal,unknown,restored = outcomes.first
raise unless normal == restored && normal.fetch("::PurchaseJob").last == "::Array[::Order::Id] | nil"
raise unless normal.fetch("::DispatchJob").last == "::Array[::String] | false"
raise unless unknown.fetch("::PairJob").last == "::String | nil" && unknown.fetch("::DispatchJob").last == "untyped"
