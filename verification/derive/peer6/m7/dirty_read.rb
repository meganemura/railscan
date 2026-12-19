require_relative "concern_read"

dir = ARGV.fetch(0)
base = File.read("#{dir}/writable.rbs")
raise unless Digest::SHA256.hexdigest(base) == "877ca301c817617c49de7ee853c772a83a595f6736a6d3dca76c9cf34f840996"
facts = JSON.load_file("#{dir}/dirty.json")
raise unless facts.size == 15 && facts.count { |f| f["assoc"] } == 1
file = "#{dir}/tracked.rbs"
File.write(file, base + File.read("#{dir}/dirty.rbs"))
actual = decode(File.read(file))
expected = facts.map { |f| ["::#{f.fetch('owner')}", f.fetch("name"), :instance, ["() -> bool"]] }
raise unless actual == decode(base) + expected
raise unless actual.map { |row| row.take(3) }.uniq.size == actual.size
p [actual.size, facts.map { |f| f["owner"] }.uniq]

output = "#{dir}/scheduled.rbs"
File.write(output, File.read(file) + File.read("#{dir}/job.rbs"))
jobs = JSON.load_file("#{dir}/jobs.json")
extra = jobs.map do |j|
  ["::#{j.fetch('owner')}", j.fetch("name"), :instance, ["() -> (::#{j.fetch('job')} | false | nil)"]]
end
rows = decode(File.read(output))
raise unless jobs.size == 2 && rows == actual + extra
raise unless rows.map { |row| row.take(3) }.uniq.size == rows.size
p rows.size
