require_relative "concern_read"
dir = ARGV.fetch(0)
base = File.read("#{dir}/poly_all.rbs")
facts = JSON.load_file("#{dir}/poly.json")
[false,true].repeated_permutation(3) do |write,cache,db|
  raw = File.read("#{dir}/poly-#{write}-#{cache}-#{db}.rbs")
  expected = facts.flat_map do |f|
    n = f.fetch("name")
    types = []
    types << ["#{n}=", "[A < ::ActiveRecord::Base | nil] (A) -> A"] if write
    types << [n, "() -> ::ActiveRecord::Base?"] if cache && db
    types << ["reload_#{n}", "() -> ::ActiveRecord::Base?"] if db
    types.map { |m,t| ["::#{f.fetch('owner')}",m,:instance,[t]] }
  end
  raise unless decode(raw) == expected
  next unless write && cache && db
  parents = JSON.load_file("#{dir}/parents.json").map(&:first).sort
  hierarchy = "class ::ApplicationRecord < ::ActiveRecord::Base\nend\n"
  parents.each { |n| hierarchy << "class ::#{n} < ::ApplicationRecord\nend\n" }
  file = "#{dir}/poly_cache.rbs"
  File.write(file, base + raw + hierarchy)
  text = File.read(file)
  rows = decode(text)
  raise unless rows == decode(base) + expected && rows.map { |r| r.take(3) }.uniq.size == rows.size
  edges = RBS::Parser.parse_signature(text).last.filter_map do |c|
    [c.name.to_s,c.super_class.name.to_s] if c.respond_to?(:super_class) && c.super_class
  end
  raise unless edges == [["::ApplicationRecord","::ActiveRecord::Base"]] + parents.map { |n| ["::#{n}","::ApplicationRecord"] }
  p [rows.size, edges.size]
end
