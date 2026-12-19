require_relative "forward_catalog"
require "prism"
lib,base,out = ARGV
pin("#{base}/certificate.json","fd35469aa8f2288c8de359d608af4d2543a5bc7375ace425187f40037bacb585")
sources = {"persistence"=>"160a406910c707f2bf9daf77882a4d1c5bf3b395249a4f8bc678611cfcf7fc05",
           "transactions"=>"554f7c061e14b7c38b95395a9d96bd210023355019bea1e91d88cc309354684e"}
tails = {"persistence"=>{toggle:"self",toggle!:"toggle(attribute).update_attribute(attribute, self[attribute])",
          update_attribute:"save(validate: false)"},
         "transactions"=>{save:"with_transaction_returning_status { super }"}}
sources.each do |name,sha|
  ast = Prism.parse(pin("#{lib}/#{name}.rb",sha))
  raise unless ast.success?
  ns = [ast.value]
  ns.each{|n|ns.concat(n.compact_child_nodes)}
  tails.fetch(name).each do |id,tail|
    defs = ns.grep(Prism::DefNode).select{|d|d.name==id && !d.receiver}
    raise id.to_s unless defs.one? && defs.first.body.body.last.slice==tail
  end
end
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
original = {}
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  raw = File.read(path)
  edits = []
  RBS::Parser.parse_signature(raw).last.each do |c|
    next unless c.respond_to?(:members)
    ms = c.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:instance}
    toggle = ms.find{|m|m.name==:toggle!}
    next unless toggle
    save = ms.find{|m|m.name==:save}
    next unless save && save.overloads.map{|o|o.method_type.type.return_type.to_s}==["bool?"]
    raise unless toggle.overloads.one?
    old = toggle.overloads.first.method_type.type.return_type
    raise unless old.to_s=="untyped"
    key = c.name.to_s
    raise if original.key?(key)
    original[key] = [path.delete_prefix(out+"/"),branches(toggle).first]
    edits << [old.location.start_pos,old.location.end_pos]
  end
  edits.sort.reverse_each{|a,b|raw[a...b]="bool?"}
  File.write(path,raw) unless edits.empty?
end
raise original.size.to_s unless original.size==22
b,n = builder(out)
interfaces = b.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
good = original.map do |owner,(path,before)|
  definition = interfaces[owner] ? b.build_interface(interfaces.fetch(owner)) : b.build_instance(n.fetch(owner))
  m = definition.methods.fetch(:toggle!)
  save = definition.methods.fetch(:save)
  raise owner unless bound(m,owner) && m.method_types.map(&:to_s)==[before.sub(/untyped\z/,"bool?")] &&
    save.method_types.map{|t|t.type.return_type.to_s}==["bool?"]
  deps = ["toggle!","toggle","update_attribute","save","transaction"].map{|x|owner+"#"+x}
  {rule:{forward:{inner:{forward:{inner:{wrap:{inner:"save"}}}}}},deps:,active:deps,
   returns:m.method_types.map{|t|t.type.return_type.to_s}}
end
bad = good.flat_map{|r|r[:deps].map{|d|r.merge(active:r[:deps]-[d])}+[r.merge(returns:["bool"]),r.merge(returns:["true?"])]}
file = "#{out}/status.json"
File.write(file,JSON.generate(good+bad))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/GeneratedStatus.lean",file)
raise log[0,320] unless ok.success? && JSON.parse(log.lines.last)==[true]*good.size+[false]*bad.size
File.write("#{out}/toggle.json",JSON.generate({sources:,tails:,original:}))
p [good.size,bad.size,original.keys.count{|k|interfaces.key?(k)}]
