require_relative "data_owner"
require_relative "owner_kinds"
require_relative "bridge133"
root,dir = ARGV
rows = Bridge133.inventory(root)
original = rows.map { _1[:key] }
ids = rows.flat_map { _1[:slots].map { |x| x[:id] } }
DataOwner.bind(root,rows)
after = rows.flat_map { _1[:slots].map { |x| x[:id] } }
raise unless ids == after && ids.size == 1143 && ids.uniq.size == ids.size
changed = rows.zip(original).filter_map { |r,k| r[:slots].last[:index] unless r[:key] == k }
raise unless changed == [487,488]
text = File.read("#{dir}/candidate.rbs")
OwnerKinds.check(root,text)
begin
  OwnerKinds.check(root,text.sub("module ::InactiveUser","class ::InactiveUser"))
  abort "wrong kind accepted"
rescue RuntimeError => e
  raise unless e.message == "owner kind ::InactiveUser"
end
rows = Bridge133.inventory(root)
rows.find { _1[:slots].last[:index] == 487 }[:site][1] += 1
begin
  DataOwner.bind(root,rows)
  abort "offset change accepted"
rescue RuntimeError => e
  raise unless e.backtrace.first.include?("data_owner.rb")
end
puts "1143 IDs unchanged, two key changes, bad kind and offset rejected"
