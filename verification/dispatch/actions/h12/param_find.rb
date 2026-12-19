require "json"
require "digest"
require "rbs"
root,manifest,out=ARGV
sites=JSON.parse(File.read(manifest))
sites.fetch("pins").each{|path,h|raise path unless Digest::SHA256.file(File.join(root,path)).hexdigest==h}
pins={"hats"=>["find_hat!","7ae68cff986e879f83ad7792b21a39ad670430aeba0512a87f13431417d19cfe",[89,91]],
      "stories"=>["update_resubmit_comment_attributes","cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd",[615]]}
user=File.read("#{root}/sig/sigfactory/user.rbs")
hat=File.read("#{root}/sig/sigfactory/hat.rbs")
raise unless user.include?("def wearable_hats: () -> ::Hat::ActiveRecord_Associations_CollectionProxy")
proxy=hat.split("class ::Hat::ActiveRecord_Associations_CollectionProxy ").fetch(1).split(/^end$/).first
raise unless proxy.lines.any?{|l|l.include?("def find_by:") && l.rstrip.end_with?("-> ::Hat?")}
raise unless hat.lines.any?{|l|l.include?("def self.find_by:") && l.rstrip.end_with?("-> ::Hat?")}
hold=ENV["HOLD"]
rows=pins.map do |key,(name,pin,lines)|
  path="app/controllers/#{key}_controller.rb"
  raise unless sites["pins"][path]==pin
  reads=sites["rows"].select{|p,scope,pos,_,direct|p==path && scope.first==name && direct && lines.include?(pos["line"])}
  raise unless reads.size==lines.size
  deps=%w[user_or_nil no_unknown_user_writes stable_dispatch association_find_by standard_missing closed_entries]
  deps<<(key=="hats" ? "class_find_by" : "ordinary_assignment")
  active=!deps.include?(hold)
  file="sig/sigfactory/#{key}_controller.rbs"
  sig=File.read("#{root}/#{file}")
  from="private def #{name}: () ?{ (?) -> untyped } -> untyped"
  raise unless sig.scan(from).one?
  sig=sig.sub(from,from.delete_suffix("untyped")+"::Hat?") if active
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}.new",sig)
  File.rename("#{out}/#{file}.new","#{out}/#{file}")
  {path:,pin:,name:,reads:,deps:,active:}
end
p rows.map{|r|[r[:name],r[:active]]}
File.write("#{out}/hat-proof.json",JSON.pretty_generate({rows:,hold:,verified:false,contracts:[user,hat].map{|s|Digest::SHA256.hexdigest(s)}}))
