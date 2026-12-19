require_relative "concern_read"

dir = ARGV.fetch(0)
rows = decode(File.read("#{dir}/initialized_hosts.rbs"))
delegate = ["::ModNote", "username", :instance, ["() -> ::String?"]]
JSON.load_file("#{dir}/hosts.json").each_with_index do |h, i|
  key = ["::#{h.fetch('owner')}", h.fetch("field")]
  expected = rows.reject { |row| row.take(2) == key }
  raise key.inspect unless expected.size == 20
  expected << delegate unless key == ["::User", "username"]
  actual = decode(File.read("#{dir}/lost#{i}.rbs"))
  raise key.inspect unless actual == expected
end
puts "21 binding cuts reconciled"
