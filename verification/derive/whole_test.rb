require "json"
require "open3"
require "tmpdir"
base = File.read(ARGV.fetch(0))
Dir.mktmpdir do |dir|
  file = "#{dir}/mutated.json"
  [
    ->(g) { g.pop },
    ->(g) { g[0]["slots"][0]["id"] = g[1]["slots"][0]["id"] },
    ->(g) { g.find { _1["declared"] }["slots"][0]["decoded"] = "::Unexpected" },
    ->(g) { m=g.find { _1["declared"] }; m["declared"]=false; m["slots"].each { _1["decoded"]=nil } },
    ->(g) { g.find { !_1["declared"] }["slots"][0]["decoded"] = "::String" }
  ].each do |mutate|
    g = JSON.parse(base)
    mutate.call(g)
    File.write(file,JSON.generate(g))
    log,ok = Open3.capture2e("lean","--run","#{__dir__}/WholeLedger.lean",file)
    raise log if ok.success? || !log.include?("invalid cohort or mismatched signature")
  end
end
puts "5 ledger mutations rejected"
