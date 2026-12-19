require "json"
require "digest"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
sig="#{root}/sig/sigfactory"
pins={"tag"=>"6279d68ff158e43adf37a2f6050c1d34b742552c3144c40d07de3cd9c786516f","tag_filter"=>"c6e258e162640ea8c59ec265220af2bd8ff1921643448b72dcdf1f1f11e02439"}
raise unless pins.all?{|f,h|Digest::SHA256.file("#{root}/app/models/#{f}.rb").hexdigest==h}
deps={group:%w[no_default_group ordinary_count bigint_tag_id],plain:%w[no_default_group ordinary_count],map:%w[active_tag_relation core_select_map]}
deps[:write]=deps[:group]+%w[integer_or_nil_to_i closed_writer no_mass_assignment]
deps[:read]=deps[:write]+deps[:plain]+%w[no_other_ivar_writes ordinary_or_assign fresh_or_certified_state]
active=deps.transform_values{|v|!v.intersect?(held)}
filter=File.read("tmp/pre195filter.rbs")
if active[:group]
  filter.sub!("  def self.group: ","  def self.group: (:tag_id) -> (::TagFilter::ActiveRecord_Relation & ::_TagGroups)\n                | ")
  filter+="\ninterface _TagGroups\n  def count: () -> ::Hash[::Integer, ::Integer?]\nend\n"
end
if active[:plain]
  filter.sub!(/^(  def self.where: .*?)$/,'\1'+"\n                | (tag_id: ::Integer) -> (::TagFilter::ActiveRecord_Relation & ::_PlainCount)")
  filter+="\ninterface _PlainCount\n  def count: () -> ::Integer\nend\n"
end
tag=File.read("tmp/pre195.rbs")
tag.sub!(/^(  def filtered_count=: ).*$/,'\1(::Integer) -> ::Integer') if active[:write]
tag.sub!(/^(  def filtered_count: .* -> )untyped$/,'\1::Integer') if active[:read]
tag.sub!(/^(  def self.all_with_filtered_counts_for: .* -> )::Array\[untyped\]$/,'\1::Array[::Tag]') if active[:map]
File.write("#{sig}/tag.rbs",tag)
File.write("#{sig}/tag_filter.rbs",filter)
File.write("#{root}/memo195-proof.json",JSON.pretty_generate({pins:,deps:,active:,held:,writer:19,write:54,read:85}))
