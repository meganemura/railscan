require "json"
prefix=ARGV.fetch(0)
{"none"=>"1111","171"=>"0000","177"=>"1001","191"=>"1101",
 "lookup"=>"1001","constructor"=>"1110","record"=>"1101"}.each do |hold,mask|
  facts=JSON.parse(File.read("#{prefix}-#{hold}.json")).fetch("facts")
  raise hold unless %w[input hosts record result].map{|k| facts.fetch(k).fetch("active") ? 1 : 0}.join==mask
end
def probe(x)
  Array(x).filter_map do |item|
    next unless item.is_a?(Hash)
    values=Array(item["a"] || item["b"])
    next if values.empty?
    item
  end
end
seed=[nil,false,true,0,1.0,"x",[],{},[1,2],{"k"=>42}]
objects=seed.product(seed).map{|a,b|{"a"=>a,"b"=>b}}
domain=seed+objects
inputs=domain+domain.product(domain)
inputs.each do |x|
  items=x.is_a?(Array) ? x.grep(Hash) : []
  expected=items.reject do |item|
    a=item["a"]
    v=(a.nil? || a==false) ? item["b"] : a
    v.nil? || v==[] || v=={}
  end
  raise unless probe(x)==expected
end
good={"b"=>1}
custom=Object.new
custom.define_singleton_method(:to_a){[good]}
raise unless probe(custom)==[good]
aliased=[good]
other=aliased
initial=aliased.size
seen=Array(aliased).filter_map.with_index do |entry,i|
  other << good if i.zero?
  entry if Hash===entry
end
raise unless seen.size>initial
p inputs:inputs.size,positive:inputs.count{|x|!probe(x).empty?}
