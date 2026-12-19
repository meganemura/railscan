require "digest"
require "json"
require "rbs"
base,out,lib,report=ARGV
pins={"associations.rb"=>"3a334c8cecdfe056776732f7210802de41caf7487130ae44dd231d1128209096",
      "reflection.rb"=>"faf34ead6994d8b4641d2af54f693f6eb1558e86c297d872c9d4f8180f56c058"}
pins.each{|name,h|raise name unless Digest::SHA256.file("#{lib}/#{name}").hexdigest==h}
held=ENV.fetch("HOLD","").split(",")
path="sig/sigfactory/active_record/associations/class_methods.rbs"
sig=File.read("#{base}/#{path}")
files=JSON.parse(File.read(report)).fetch("files")
rows=%w[belongs_to has_many has_one].map do |name|
  owner="::ActiveRecord::Associations::ClassMethods"
  sites=files.flat_map do |f|
    Array(f["calls"]).filter_map do |c|
      next unless c["method_decls"]==["#{owner}##{name}"]
      [f["path"],c["start"],c["receiver_type"]]
    end
  end
  deps=[name,"standard_builders","stable_lookup","standard_registration","closed_prior_reflections","symbol_keys","no_hash_mutation"]
  active=(deps&held).empty?
  old=sig.lines.grep(/^  def #{name}: .* -> untyped$/)
  raise unless old.one?
  type="::Hash[::Symbol, ::ActiveRecord::Reflection::AbstractReflection]"
  sig=sig.sub(old.first,old.first.sub(/untyped$/,type)) if active
  {owner:,name:,type:,deps:,sites:,active:}
end
extra=rows.any?{|r|r[:active]} ? "class ::ActiveRecord::Reflection::AbstractReflection\nend\n" : ""
RBS::Parser.parse_signature(extra+sig)
File.write("#{out}/sig/registration.rbs",extra)
File.write("#{out}/#{path}",sig)
File.write("#{out}/assoc-proof.json",JSON.pretty_generate({rows:,pins:,held:,report:Digest::SHA256.file(report).hexdigest,verified:false}))
p rows.map{|r|[r[:name],r[:sites].size]}
