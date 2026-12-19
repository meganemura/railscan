require "json"
# Impact manifest only. Rebuild from before aggregate_exit before consuming RBS.
floats,shapes,jobs=ARGV.map { JSON.parse(File.read(_1)) }
raise unless [floats,shapes,jobs].map { _1.fetch("boot") }.uniq.one?
deps={}
[floats,shapes,jobs].each do |stage|
  stage.fetch("plans").each do |plan|
    next unless stage.fetch("changes").include?(plan.fetch("change"))
    key=plan.fetch("change").first
    raise if deps.key?(key)
    deps[key]=plan.fetch("ids").dup
  end
end
producer=["::FlaggedCommenters",false,"commenters"]
controller=["::Mod::FlaggedController",false,"commenters"]
deps[controller]=deps.fetch(producer).dup
row=deps.fetch(["::FlaggedCommenters",false,"aggregates"])
floats["changes"].each { |change| deps.fetch(change.first).concat(row).uniq! }
impact=deps.values.flatten.uniq.to_h do |id|
  [id,deps.select { |_,ids| ids.include?(id) }.keys]
end
raise unless impact.fetch("Rails.cache.fetch").size==7 && impact.fetch("GlobalID").size==2
raise unless impact.fetch("aggregate_exit.numeric_aliases").size==3
puts JSON.pretty_generate({impact:,boot:jobs["boot"],scope:"only listed 9 slots; invalidate before replay, no independent proof presumed"})
