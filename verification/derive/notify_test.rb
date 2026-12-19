require "tmpdir"
require "open3"
require "json"
raw = File.read(ARGV.fetch(0))
Dir.mktmpdir do |dir|
  path = "#{dir}/mutated.json"
  [->(xs) { xs.delete_at(5) },
   ->(xs) { xs[5]["routes"].pop },
   ->(xs) { xs[5]["routes"][1] = xs[5]["routes"].first },
   ->(xs) { xs[4]["routes"][0]["deps"].delete("history") },
   ->(xs) { xs[5]["expected"] << "::String" }].each do |change|
    xs = JSON.parse(raw)
    change.call(xs)
    File.write(path,JSON.generate(xs))
    log,ok = Open3.capture2e("lean","--run","#{__dir__}/Delivery.lean",path)
    raise log if ok.success? || !log.include?("route inventory mismatch")
  end
end
puts "5 route mutations rejected"
