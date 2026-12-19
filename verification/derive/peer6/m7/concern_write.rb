require_relative "concern_read"

dir = ARGV.fetch(0)
base = File.read("#{dir}/open_projection.rbs")
file = "#{dir}/writable.rbs"
File.write(file, base + File.read("#{dir}/writes.rbs"))
expected = JSON.load_file("#{dir}/hosts.json").map do |h|
  ["::#{h.fetch('owner')}", "#{h.fetch('field')}=", :instance, ["[A] (A) -> A"]]
end
rows = decode(File.read(file))
raise unless rows == decode(base) + expected
raise unless rows.map { |row| row.take(3) }.uniq.size == rows.size
p rows.size

expected.each_index do |i|
  kept = expected.dup
  kept.delete_at(i)
  raise unless decode(File.read("#{dir}/writeLoss#{i}.rbs")) == kept
end
raise unless decode(File.read("#{dir}/apiLoss.rbs")).empty?
raise unless decode(File.read("#{dir}/guardLoss.rbs")) == expected.select { |r| r[1] == "username=" }
puts "23 writer cuts reconciled"
