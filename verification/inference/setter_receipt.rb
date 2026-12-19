# frozen_string_literal: true
require_relative "setter_audit"
root,excerpt = ARGV
data = JSON.parse(File.read(excerpt))
rows = data.fetch("plans").flat_map { _1.values_at("edge","writer") }.compact
writers = data["plans"].select { _1["writer"] }
ledger = {"boot"=>data.fetch("boot"),"rows"=>rows}
writers.each do |plan|
  path = plan.fetch("edge").fetch("site").first
  source = File.read(File.join(root,path))
  proofs = SetterBridge.derive(source,path,data,ledger,data["boot"])
  same = proofs.select { |p| [p[:key].first,false,p[:key].last.to_s] == plan["key"] }
  raise unless same.one?
  proof = same.first
  raise unless proof[:type] == plan["to"] && proof[:seed][:origin][:plan]["key"] == plan["dep"]
  raise unless SetterBridge.derive(source,path,data,ledger,data["boot"],revoke:"reload").empty?
  puts JSON.generate(key:plan["key"],type:proof[:type],boot:data["boot"],duplicate:true,verified:false)
end
