require_relative "wb_blob_state"
require "prism"
root,full,dir,out=ARGV
pins=BlobState::PINS.merge(
 "purge_one.rb"=>"b2f1c96df39e28b03eaf442e15487e41f87b8abc67ccc6881936ceceb15f3d17",
 "association.rb"=>"f4cab10639f0fc3ee9709baabf69aae515f51ff09f92212591002ea467ecfa15",
 "singular_association.rb"=>"14c118054b3fcbaa8744ac16fe30bae13ed97b75544a337c68e268dc8d491d6e",
 "has_one_association.rb"=>"990881a3864bc1a6d68b0fbad931a6632b21c50c05452beef9b496d61f312e38")
pins.each{|p,h|raise unless Digest::SHA256.file(dir+"/"+p).hexdigest==h}
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files=JSON.parse(File.read(full+"/facts.json"))["inputs"]["files"]
nodes=%w[app/controllers/books_controller.rb app/models/book/accessable.rb app/models/book.rb].map do |path|
  src=File.binread(root+"/"+path)
  raise unless Digest::SHA256.hexdigest(src)==files.fetch(path)
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value
end
calls=[]
nodes.first.breadth_first_search do |n|
  calls<<n if Prism::CallNode===n && n.name==:fingerprint
  false
end
raise unless calls.map{|n|n.location.start_line}.sort==[31,62]
hold=ENV.fetch("HOLD","").split(",")
reset=%w[proxy_dispatch purge_delegate normal_reset association_writer standard_has_one]
guard=reset+%w[same_owner no_reassignment no_concurrent_reload coherent_cache]
paths=calls.sort_by{|n|n.location.start_line}.map do |n|
  line=n.location.start_line
  {line:,receiver:n.receiver.slice,without_reset:"unknown",
   after_normal_reset:line==62 && !hold.intersect?(guard) ? "checksum_skipped" : "unknown"}
end
File.write(out,JSON.pretty_generate({boot:,pins:,paths:,reset:,guard:,hold:,
  purge_return:hold.intersect?(reset) ? "untyped" : "nil",verified:false,rename:false,
  condition:"JSON update, remove flag true, normal return from purge, same receiver. Other paths remain open."}))
