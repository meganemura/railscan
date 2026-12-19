store = ActiveSupport::Cache::MemoryStore.new
keys = ["plain", "object/7"]
expected = ["text", ["value"]]
keys.zip(expected).each do |key,value|
  raise unless store.fetch(key) { value } == value
  raise unless store.fetch(key) { raise "unexpected miss" } == value
end
store.write(:plain,42)
raise unless store.fetch("plain") { "text" } == 42
raise unless store.fetch(keys.last) { raise "independent key lost" } == expected.last
puts "two hits, two misses, normalized key collision, independent hit"
