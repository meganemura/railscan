require_relative "forward_catalog"
require "prism"
app,root,joined,core,out=ARGV
audit=JSON.parse(pin("#{root}/partition.json","81db7b20b755e5eb1bfd22c715ac6c62198d1980c3cf408c1fa28b2e8afd9d7c")).first
prior=JSON.parse(pin(joined,"9df4768914a64ab703a616ff3aa05a9b0b21ba83bad31443f65aa47701732c31")).first["rows"]
model="app/models/first_run.rb"
pin("#{app}/#{model}","187ccb11baba60cad7308244149a2a44696f9b75da4a6dc199bd7c39831e9944")
r=prior.find{|x|x["key"]==JSON.generate([model,7,"new","User"])}
row=r.dig("evidence","earlier","item","proof","forwarded","row")
keys=%w[name email_address password]
sites=DATA.flat_map do |line|
  path,digest=line.split
  tree=Prism.parse(pin("#{app}/#{path}",digest))
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  ns.grep(Prism::CallNode).filter_map do |n|
    next unless n.receiver&.slice=="FirstRun" && n.name==:create!
    raise unless n.arguments.arguments.one? && !n.block
    arg=n.arguments.arguments.first
    if path.start_with?("test/")
      raise unless Prism::HashNode===arg && arg.elements.map{|x|
        raise unless Prism::SymbolNode===x.key && Prism::StringNode===x.value
        x.key.value
      }==keys
    else
      raise unless arg.slice=="user_params"
    end
    id=JSON.generate([path,n.location.start_offset,"create!",n.location.end_offset])
    raise unless audit["missing"].include?(id)
    {site:id,deps:[path,model,"owner:User","dispatch","effective_rbs","source","virtual","firstRun"]+
      (path.start_with?("test/") ? ["record"] : ["permit"])}
  end
end
raise unless sites.size==3
b,map=builder(root)
build=lambda{|name|b.build_singleton(map.fetch("::"+name))}
ctor=build.call("User").methods.fetch(:new).method_types.map(&:type)
record=ctor.filter_map{|f|f.required_positionals.first&.type}.grep(RBS::Types::Record)
raise unless record.one? && record.first.fields.empty?
opt=record.first.optional_fields
raise unless keys.all?{|k|opt.fetch(k.to_sym).to_s=="::String"} &&
  opt.fetch(:role).types.map(&:to_s).include?(":administrator")
controller=b.build_instance(map.fetch("::FirstRunsController")).methods.fetch(:user_params)
lhs=controller.method_types.map{|m|m.type.return_type.to_s}
raise unless lhs.one? && ctor.any?{|f|f.required_positionals.map{|p|p.type.to_s}==lhs}
entry=build.call("FirstRun").methods.fetch(:create!)
raise unless entry.method_types.one? && bound(entry,"::FirstRun")
fn=entry.method_types.first.type
union=fn.required_positionals.first.type.types
raise unless union.size==2 && union.first.to_s==lhs.first
fields=union.last.fields
raise unless fields.values.all?{|v|v.to_s=="::String"}
c={row:row,controller:lhs.first,recordFields:fields.keys.map(&:to_s),result:fn.return_type.to_s}
Dir.mkdir(out)
file="#{out}/rows.json"
File.write(file,JSON.generate([c,c.merge(result:"nil"),c.merge(controller:"untyped"),c.merge(recordFields:keys.take(2))]))
log,ok=Open3.capture2e({"LEAN_PATH"=>core},"lean","--run","#{__dir__}/SetupMerge.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true,false,false,false]
audit["entries"].concat(sites)
audit["missing"]-=sites.map{|s|s[:site]}
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
__END__
app/controllers/first_runs_controller.rb 5a044269c7840294e382478d4101b4f5fa48695c6ad924fc3fb5b3d29d8d7055
test/models/first_run_test.rb 2355c0a7fa2565374b972fab5fe01bdbf1b680dcb0ef6387295316a763826df9
