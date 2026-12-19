# Synthetic MRI probes of the model boundary.
cases={
  conditional: ->(x){h={"k"=>1,"v"=>(x ? x : 2)}; h.fetch("v")},
  other: ->(x){h={"k"=>1}; h["v"]=x; h.fetch("v")},
  recovered: ->(x){h={"v"=>x}; a=h; a["v"]=3; h.fetch("v")},
  rebound: ->(x){h={"v"=>x}; a=h; a={}; a["v"]=3; h.fetch("v")},
  conditional_write: ->(x){h={"v"=>x}; h["v"]=3 unless x; h.fetch("v")},
  disjoint: ->(x){h={"v"=>2}; h["u"]=x; h.fetch("v")},
  absent: ->(x){h={}; h["v"]=3 if x; h.fetch("v")},
  default: ->(x){h={}; h["v"]=3 if x; h.fetch("v","fallback")},
  nullable: ->(x){h={"v"=>nil}; h["v"]=3 if x; h.fetch("v")}
}
runs=cases.transform_values do |call|
  ["s",false,nil,1].map do |v|
    call.call(v).class.name
  rescue KeyError
    "raises"
  end
end
p runs
raise unless runs.select{|_,values|(values-["raises"]).uniq==["Integer"]}.keys==%i[recovered disjoint absent]
