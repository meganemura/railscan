require "json"
require "digest"
require "rbs"
root,full,edge,impl,out=ARGV
raise if File.exist?(out)
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
sha=Digest::SHA256.file(impl).hexdigest
raise unless sha=="3796e35b50925420ca69d53ceaf497535902d4b1b968b95d29ac3de448267c89"
info=JSON.parse(File.read(edge+".edge"))
facts=full+"/facts.json"
raise unless Digest::SHA256.file(facts).hexdigest==info["boot"] && info["boot"]=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
f=JSON.parse(File.read(facts))
image=Dir.chdir(edge){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+0.chr+Digest::SHA256.file(p).hexdigest}.join)}
raise unless image==info.fetch("image") && %w[028f04c7cfeac00ff13cf76e3d84e00a894f856d3f5fde5dd39e099796079b4b c33a7920589bedf759e673b708ba5f3a31e76bd0fb26a5e55f7c8fb179c6d633].include?(image)
names=File.read(root+"/app/models/leafable.rb")[/TYPES = %w\[ (.*?) \]/,1].split
raise unless names==%w[Page Section Picture]
helpers=f.fetch("route_helpers")
raise unless helpers.include?("edit_leafable_path")
hold=ENV.fetch("HOLD","").split(",") | info.fetch("hold")
field=info.fetch("candidates")==names && !hold.intersect?(info.fetch("needs")+info.fetch("reflect"))
routes=names.map do |name|
  controller="::#{name}sController"
  routes=f.fetch("routes").select{|r|r["controller"]==controller && r["action"]=="edit"}
  raise unless routes.one? && helpers.include?("edit_book_#{name.downcase}_path")
  [name,controller,routes.first.fetch("line")]
end
# Conditions on a particular request must not narrow the public entry.
join=%w[generated_link Leaf.leafable_name.dispatch Leaf.leafable_class.dispatch closed_constants valid_discriminator constantize inquiry ordinary_naming stable_route same_record stable_discriminator consistent_association]
rows=routes.flat_map do |name,controller,line|
  %w[public linked].map do |entry|
    candidates=entry=="linked" && !hold.intersect?(join) ? [name] : names
    {entry:,controller:,line:,candidates:,after_non_nil_guard:true,
     field_paths:name=="Page" && field && info["branches"] ? info["branches"].slice(*candidates) : nil}
  end
end
source=File.read(edge+"/leaf.rbs")
raise unless Digest::SHA256.hexdigest(source)=="e94732ae40092dc4bf54a876174247881f00b26c717ada1f2d2ddf2a071abd4f"
changes={}
family_rules={
  "self.leafable_types"=>["::Array[::String]",%w[stable_types ordinary_to_s]],
  "leafable_class"=>["("+names.map{|n|"singleton(::#{n})"}.join(" | ")+")",%w[closed_constants valid_discriminator constantize]],
  "leafable_name"=>["::String",%w[ordinary_naming inquiry closed_constants valid_discriminator constantize]]
}
family_rules.each do |name,(type,deps)|
  next if hold.include?("Leaf."+name+".dispatch") || (name=="leafable_name" && hold.include?("Leaf.leafable_class.dispatch"))
  next if hold.intersect?(deps)
  old="  def #{name}: () ?{ (?) -> untyped } -> "
  raise unless source.sub!(old+"untyped",old+type)
  changes[name]=[type,deps]
end
RBS::Parser.parse_signature(source)
Dir.mkdir(out)
File.write(out+"/leaf.rbs",source)
File.write(out+".json",JSON.pretty_generate({rows:,join:,family_rules:,changes:,hold:,sha:,boot:info["boot"],
  parent:Digest::SHA256.file(edge+".edge").hexdigest,
  requires:"reviewed routes, ordinary callbacks, closed domain and stable generated dispatch",
  unknown:"missing association or failed guards before yield; untracked reload or alternative entry",
  verified:false,rename:false}))
