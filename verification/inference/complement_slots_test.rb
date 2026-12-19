require_relative "complement_slots"
key = ["::X",false,"m","x"]
row = { "key"=>key,"kind"=>"gain","old"=>[false,"untyped"],"now"=>[true,"::String"] }
report = {"boot"=>"b","runs"=>[{"summary"=>{"slots"=>3}}],"delta"=>[row]}
ledger = {"boot"=>"b","evidence"=>[{"boot"=>"b","key"=>["X","instance","m"]}]}
a = "::X\tfalse\tm\tparam:x\n"
run = ->(src){ ComplementSlots.compare(report,ledger,src,"b") }
raise unless run.call(a)[:candidates]==1
raise unless run.call(a+a).values_at(:missing,:candidates)==[2,0]
raise unless run.call(a.sub("false","true"))[:candidates]==0
raise unless run.call(a.sub("param:x","result"))[:candidates]==0
ledger["boot"]="other"
begin
  run.call(a)
  raise "accepted stale boot"
rescue RuntimeError => e
  raise unless e.message=="boot mismatch"
end
puts "complement tests OK"
