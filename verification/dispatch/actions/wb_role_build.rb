require "rbconfig"
require "json"
require "digest"
require "rbs"
root,full,base,impl,out=ARGV
pins={
  "builder/association"=>"f4cab10639f0fc3ee9709baabf69aae515f51ff09f92212591002ea467ecfa15",
  "singular_association"=>"14c118054b3fcbaa8744ac16fe30bae13ed97b75544a337c68e268dc8d491d6e",
  "belongs_to_association"=>"3c90455e7279df62ac2acd0b813a5c02ffb1649e3a5970cef5f60c8ab0fc2848",
  "belongs_to_polymorphic_association"=>"5ce310527dd73c2f74e118338a06d79a3c8f62a93b9258708ab0dc1abf39e335"
}
pins.each{|name,sha|raise unless Digest::SHA256.file(File.join(File.dirname(impl),File.basename(name)+".rb")).hexdigest==sha}
raise unless system(RbConfig.ruby,File.join(__dir__,"wb_role_family.rb"),*ARGV)
proof=JSON.parse(File.read(out+".family"))
hold=ENV.fetch("HOLD","").split(",")
models=JSON.parse(File.read(full+"/facts.json")).fetch("models")
builders={}
%w[Leaf Edit].each do |owner|
  generated=models.find{|m|m["name"]==owner}.fetch("generated_methods")
  hits=generated.select{|m|m["name"]=="build_leafable" && !m["singleton"]}
  raise unless hits.one? && hits.first.values_at("visibility","parameters")==["public",[["rest","params"]]]
  parent=proof.fetch("ledger")[owner+"/leafable_class"]
  next unless parent
  deps=parent.fetch("deps")+["#{owner}.build_dispatch","#{owner}.writer","standard_new","singular_replace"]
  next if hold.intersect?(deps)
  types=parent.fetch("type").scan(/singleton\((::\w+)\)/).flatten
  raise unless types.size==3
  type="("+types.join(" | ")+")"
  file=out+"/"+owner.downcase+".rbs"
  source=File.read(file)
  head="  def build_leafable: (?untyped attributes) ?{ (untyped) -> void } -> "
  raise unless source.sub!(head+"untyped",head+type)
  RBS::Parser.parse_signature(source)
  File.write(file,source)
  builders[owner]={deps:,type:,normal_only:true}
end
File.write(out+".build",JSON.pretty_generate({builders:,pins:,verified:false,rename:false,
  premise:"standard constructor returns a member of selected class; no overrides of writer chain",
  excludes:"existing argument shape and block yield are not justified by this return rule"}))
