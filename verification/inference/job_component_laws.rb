# frozen_string_literal: true
require_relative "job_rounds"
require_relative "job_components"
app,baseline = ARGV
data = JSON.parse(File.read("#{baseline}/jobs.json"))
trial = ForwardingJobs.new(data["boot"],app)
raw = data["rounds"].first
build = ->(r) { Sigfactory::Parameters::Call.new(**r.transform_keys(&:to_sym)) }
seed = build.call(raw["deliveries"].fetch("::PurchaseJob").fetch(0))
links = raw["blocked"].values.select { _1.dig("arguments",0,0) == "lvar" }.map(&build)
raise unless links.size == 2
bad = seed.with(arguments:[["send","untyped"]])
other = seed.with(arguments:[["send","::Order"]])
[ [[],nil], [[seed], "::Customer"], [[seed,other],"::Customer | ::Order"], [[seed,bad],nil],
  [[seed,bad.with(receiver_type:"singleton(::AuditJob)")],nil], [[seed,bad.with(receiver_type:nil)],nil] ].each do |extras,type|
  (links + extras).permutation.each do |calls|
    result = trial.decide(calls).to_h { [_1.owner,_1.type] }
    expected = type ? {"::AuditJob"=>type,"::PurchaseJob"=>type} : {}
    raise [expected,result].inspect unless result == expected
  end
end
# A changed selector or a redefined target must not be used as a forwarding edge.
links.each do |edge|
  altered = links - [edge] + [edge.with(reached:["::Provider#perform_later"])]
  raise unless trial.decide([seed]+altered).empty?
end
p trial.rounds.size
