require_relative "forward_catalog"
base,root,out=ARGV
def interfaces(root)
  result={}
  Dir.glob("#{root}/sig/**/*.rbs").sort.each do |path|
    RBS::Parser.parse_signature(File.read(path)).last.grep(RBS::AST::Declarations::Interface).each do |d|
      next unless d.name.to_s.end_with?("::_View")
      d.members.each do |m|
        key=[d.name.to_s,m.name.to_s]
        raise if result.key?(key) || m.overloads.size!=1 || m.overloading?
        result[key]=m
      end
    end
  end
  result
end
rows=JSON.parse(File.read("#{root}/view.json"))
by=rows.to_h{|r|[r.values_at("iface","method"),r]}
before=interfaces(base)
after=interfaces(root)
raise unless before.keys==after.keys && before.size==1501 && by.size==rows.size && (by.keys-before.keys).empty?
Dir.mkdir(out)
b,_=builder(root)
names=b.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
expected=[]
read=[]
ledger=before.map do |key,old|
  iface,name=key
  new=after.fetch(key)
  src=by[key]
  branch=src && src["changed"] ? src.fetch("provider") : branches(old).first
  raise key.inspect unless branches(new)==[branch]
  effective=b.build_interface(names.fetch(iface)).methods.fetch(name.to_sym)
  expected<<{key:[iface,name,iface].to_json,visibility:"public",branches:[branch]}
  read<<{key:[iface,name,effective.defined_in.to_s].to_json,visibility:effective.accessibility,
    branches:effective.method_types.map(&:to_s)}
  a,z=slots(old),slots(new)
  raise unless a.keys==z.keys && a.all?{|k,v| !v || z[k]}
  {key:,before:a.values.count(true),after:z.values.count(true),total:a.size,provider:src&.fetch("key")}
end
File.write("#{out}/ledger.json",JSON.generate(ledger))
file="#{out}/all.json"
File.write(file,JSON.generate([expected,read]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Whole.lean",file)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)
p [:before,:after,:total].map{|k|ledger.sum{|r|r[k]}}
p ledger.group_by{|r|r[:after]==r[:total] ? :full : r[:after].zero? ? :none : :partial}.transform_values(&:size)
