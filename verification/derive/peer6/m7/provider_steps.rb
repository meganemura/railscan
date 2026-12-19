require_relative "forward_catalog"
facts,ledger,origins,out = ARGV
boot = JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
rows = JSON.parse(pin(ledger,"67ec34e5205948344e0313032e06cb2621e345adf2606f209d2cccfd2fe4a06d"))
cases = JSON.parse(pin(origins,"bd7b4e9554843f40c99bcfa6f3e00f746b05e2851185d98037e9ace9773cf2be"))
positive = cases.take(117)
raise unless positive.map{|r|r.values_at("owner","label")}.uniq.size==117
removed = positive.select{|r|r["role"]=="leafable" && %w[create bang].include?(r["row"]["method"])}
raise unless removed.map{|r|r.values_at("owner","label")}.sort==%w[Edit Leaf].product(%w[create_leafable create_leafable!]) &&
  removed.all?{|r|r["poly"] && !r["table"] && !r["row"]["present"]}
spaces = boot.fetch("namespaces").to_h{|n|[n["name"],n]}
result = rows.map do |r|
  iface,name = r["key"]
  owner = iface.delete_prefix("::").delete_suffix("::_View")
  contexts = boot.fetch("views").select{|v|v["helpers"].include?(owner)}
  target = r["provider"].to_s.split("#").first.to_s.delete_prefix("::")
  matches = contexts.map do |v|
    candidates = v["helpers"].select do |m|
      spaces[m]&.fetch("defined_methods")&.any?{|d|d["name"]==name && !d["singleton"]}
    end
    [v["owner"],candidates,v["helper_methods"].any?{|d|d["name"]==name},v["helpers"].include?(target)]
  end
  kind = if r["after"]==0
    "held"
  elsif target.start_with?("controller:") || target.end_with?("::HelperMethods")
    "controller"
  elsif !spaces.key?(target)
    "external"
  elsif matches.any? && matches.all?{|_,ms,helper,inside|ms==[target] && !helper && inside}
    "one_visible"
  else
    "ambiguous"
  end
  r.merge("group"=>kind,"contexts"=>matches)
end
raise unless result.size==1501 && result.sum{|r|r["after"]}==2214
File.write(out,JSON.generate({removed:,result:}))
p result.group_by{|r|r["group"]}.transform_values{|v|[v.size,v.sum{|r|r["after"]},v.sum{|r|r["total"]}]}
