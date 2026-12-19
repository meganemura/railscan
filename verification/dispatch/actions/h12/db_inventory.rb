require "json"
original,out=ARGV
rows=JSON.parse(File.read("#{out}/db-proof.json")).fetch("rows")
expected={}
Dir["#{original}/sig/sigfactory/*.rbs"].each do |path|
  source=File.read(path)
  next unless source =~ /^class ::(\w+) < ::ApplicationRecord$/
  owner=$1
  after=File.readlines("#{out}/sig/sigfactory/#{File.basename(path)}")
  source.lines.each_with_index do |line,i|
    next unless line =~ /^  def (\w+)_for_database: \(\) -> untyped$/
    key=[owner,$1]
    raise if expected.key?(key)
    expected[key]=after.fetch(i)
  end
end
raise unless expected.size==340 && rows.size==340
rows.each do |row|
  result=row.fetch("active") ? row.fetch("type") : "untyped"
  key=row.values_at("owner","name")
  raise key.inspect unless expected.delete(key)=="  def #{key.last}_for_database: () -> #{result}\n"
end
raise unless expected.empty?
p rows.select{|r|r["active"]}.map{|r|r["type"]}.tally
