require "json"
require "digest"
root,relation,proxy,out,withdraw=ARGV
pins={
  relation=>"729e045b3969ca83a17308083391674241f375b95472177faadf55e7d3303d84",
  proxy=>"bc2474ad43b76246c06acdc353e1d1981b120c609865a3146d5b7e674cdf1191"
}
{
  relation:"28bc2816c78f17fe10d8854fb9772a57c378e1e90ddff64f7d1cf4aa1fa88abb",
  collection_proxy:"79a76a01de674648b240e35cb91119bf2191fda12dea605b5c295564a17dd33e",
  collection_association:"2884739783afdb712b4f283dbdd2d0c2547a270d022a1f4749558798a98b9450",
  has_many_association:"80b487227fd95d646f62c54b8c503f53bd35cfeeed814a3a129e34ab41be0557",
  has_many_through_association:"70e6b17ee935ea60a1c2d42eac4588b9ff4be7786cb2a998ab32a1e79abf903d"
}.each{|name,hash|pins[File.join(root,"#{name}.rb")]=hash}
pins.each{|path,hash|raise path unless Digest::SHA256.file(path).hexdigest==hash}
raise unless [nil,"proxy","update","delete"].include?(withdraw)
direct=%w[update delete]-[withdraw]
def replace_result(text,name)
  pattern=/^  def #{name}: .* -> untyped$/
  raise unless text.scan(pattern).one?
  text.sub(pattern){|s|s.sub(/untyped$/,"::Integer")}
end
rbs=File.read(relation)
direct.each{|name|rbs=replace_result(rbs,"#{name}_all")}
File.write(out+".relation.rbs",rbs)
text=File.read(proxy)
text=replace_result(text,"delete_all") unless withdraw
File.write(out+".proxy.rbs",text)
File.write(out+".json",JSON.generate({
  pins:pins,requires:["standard lookup and tap","with_connection returns block result","adapter affected row counts are Integer"],
  relation:direct.map{|n|["#{n}_all",["none returns zero","connection.#{n} then reset"]]},
  proxy_delete: withdraw ? nil : ["only standard HasMany and HasManyThrough","nullify via update_all","delete via delete_all","destroy counts Integer","normal return after counter and scope effects"],
  separate:"distinct depends on wb_forward_result proxy premises",verified:false,rename:false
}))
