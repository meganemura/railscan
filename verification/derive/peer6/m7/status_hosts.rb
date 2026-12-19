require_relative "forward_catalog"
require_relative "send_path"
facts,root,status,out=ARGV
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
b=JSON.parse(pin(status,"cfafdf817ae011e6d77b28909bfbecb2d5533c216667bab651eb18f58f4a892f"))
ns=fs.fetch("namespaces").to_h{|r|[r.fetch("name"),r]}
paths=fs.fetch("models").map{|m|m.fetch("name")}.sort.to_h{|h|[h,walk(ns,h).uniq]}
loader=RBS::EnvironmentLoader.new
%w[logger forwardable tempfile erb json net-http timeout uri socket openssl].each{|lib|loader.add(library:lib)}
loader.add(path:Pathname(root+"/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
classes=env.class_decls.keys.to_h{|k|[k.to_s,k]}
output=b.fetch("keys").zip(b.fetch("rows")).map do |key,c|
  owner,name=key.delete_prefix("::").split("#")
  hosts=if owner.end_with?("::_Shared")
    paths.select{|_,p|p.include?(owner.delete_suffix("::_Shared"))}.keys
  else
    [owner.delete_suffix("::_Record")]
  end
  raise key if hosts.empty?
  calls=c.fetch("deps").filter_map{|d|d.split("#",2)[1]}
  if c["returns"].any?{|s|s.end_with?("?")}
    calls.concat(%w[with_transaction_returning_status implicit_persistence_transaction create_or_update])
  end
  calls=(calls+[name]).uniq
  evidence=hosts.map do |h|
    path=paths.fetch(h)
    m=builder.build_instance(classes.fetch("::"+h)).methods.fetch(name.to_sym)
    returns=m.method_types.map{|t|t.type.return_type.to_s}
    raise key unless m.accessibility==:public && returns==c.fetch("returns")
    conflicts=path.flat_map do |k|
      ns.fetch(k).fetch("defined_methods").filter_map do |x|
        k+"#"+x["name"] if !x["singleton"] && calls.include?(x.fetch("name"))
      end
    end
    {host:h,path:,conflicts:,provider:m.defined_in.to_s,returns:}
  end
  {key:,calls:,evidence:}
end
File.write(out,JSON.generate(output))
p output.flat_map{|r|r[:evidence]}.map{|x|x[:path].empty? ? :absent : x[:conflicts].empty? ? :candidate : :conflict}.tally
