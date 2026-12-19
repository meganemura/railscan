# Compare invalidation against full lookup after primitive changes.
require_relative "impact"
count = dirty = unchanged = 0
chain = [[:m1, :m], [:c, :c], [:m2, :m], [:base, :base]]
[:absent, 1, 2].repeated_permutation(3) do |values|
  table = [:m, :c, :base].zip(values).to_h { |owner, value| [[owner, :x], value] }
  read = ->(path, slots) { Impact.reads(0, :receiver, :x, path, slots) }
  old = read.call(chain, table)
  next unless old
  verify = lambda do |path, slots, changes|
    count += 1
    hit = Impact.dirty?(old, changes)
    dirty += 1 if hit
    now = read.call(path, slots)
    raise [old, changes, now].inspect if !hit && old != now
    unchanged += 1 if !hit
  end
  [:m, :c, :base].product([:x, :y], [:absent, :undef, 3]).each do |owner, name, value|
    verify.call(chain, table.merge([owner, name] => value), [[:slot, owner, name]])
  end
  chain.each_index do |i|
    before = chain.take(i).last&.first
    edge = [[:edge, before, chain[i].first]]
    verify.call(chain.dup.insert(i, [:new, :new]), table.merge([:new, :x] => 4), edge)
    shorter = chain.dup
    shorter.delete_at(i)
    verify.call(shorter, table, edge)
  end
  raise unless Impact.dirty?(old, [:unknown]) && Impact.dirty?(old, [[:entry, 0]])
  raise if Impact.dirty?(old, [[:entry, 1]])
end
p({count:, dirty:, unchanged:})
