require_relative "forward_catalog"
facts,out=ARGV
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
hosts={}
fs.fetch("views").each do |view|
  owner=view.fetch("owner")
  raise if hosts.key?(owner)
  hosts[owner]=view.fetch("helper_methods").map do |m|
    raise unless m.fetch("visibility")=="public" && !m.fetch("singleton")
    m.fetch("name")
  end
  raise unless hosts[owner].uniq==hosts[owner]
end
groups=hosts.keys.map{|h|[h]}
groups.concat(fs.fetch("templates").map{|t|t.fetch("owners").sort}.uniq.select{|os|os.size>1})
seen={}
domain=groups.flat_map do |os|
  raise unless os.uniq==os
  k=os.one? ? "::Sigfactory::Views"+os.first : "::Sigfactory::Shared::View"+Digest::SHA256.hexdigest(os.join(" "))[0,12]
  raise if seen.key?(k)
  seen[k]=true
  os.map{|o|hosts.fetch(o)}.reduce(:&).sort.map do |name|
    {view:k,name:,hosts:os.map{|o|o.delete_prefix("::")}}
  end
end
File.write(out,JSON.generate(domain))
p [hosts.size,hosts.values.sum(&:size),groups.size,domain.size,domain.sum{|r|r[:hosts].size}]
