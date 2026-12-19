require "json"
require "active_record"
raise unless ActiveRecord::VERSION::STRING=="8.1.4.1" && ActiveModel::VERSION::STRING=="8.1.4.1"
dir=ARGV.fetch(0)
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:probes)
rows=[]
JSON.load_file("#{dir}/attributes.json").group_by{|f|f["owner"]}.each do |owner,fields|
  cls=Class.new(ActiveRecord::Base)
  Object.const_set("Probe#{owner.delete_prefix("::")}",cls)
  cls.table_name="probes"
  fields.each do |f|
    opts=f["defaultFalse"] ? {default:false} : {}
    cls.attribute(f["field"],f["kind"].to_sym,**opts)
  end
  probe=cls.new
  fields.each do |f|
    k=f["field"]
    raise k unless probe.public_send(k)==(f["defaultFalse"] ? false : nil)
    [k,k+"="].each{|name|raise name unless probe.public_method(name).owner.to_s=="#{cls}::GeneratedAttributeMethods"}
    [nil,"",true,false,1,0,-1,"0023","false","x","0","off","F","no",nil].each do |raw|
      ret=probe.public_send(k+"=",raw)
      read=probe.public_send(k)
      raise unless ret.equal?(raw)
      rows<<{owner:owner,field:k,input:raw,output:read,writer:ret}
    end
  end
end
File.write("#{dir}/probe_attributes.json",JSON.pretty_generate(rows))
p rows.size
# Capture only within one process. These identities cannot be persisted across boots.
controls=[]
JSON.load_file("#{dir}/attributes.json").each do |f|
  cls=Object.const_get("Probe#{f["owner"].delete_prefix("::")}")
  [f["field"],f["field"]+"="].each do |name|
    probe=cls.new
    probe.singleton_class # Fix the lookup class before comparing Method instances.
    baseline=probe.public_method(name)
    original=baseline.owner.instance_method(name)
    good=lambda do
      now=probe.public_method(name)
      now.owner.equal?(baseline.owner) && now==baseline
    rescue NameError
      false
    end
    raise unless good.call
    replacement=name.end_with?("=") ? ->(_value){ :changed } : ->{ :changed }
    probe.define_singleton_method(name,&replacement)
    raise if good.call
    probe.singleton_class.send(:remove_method,name)
    raise unless good.call
    owner=baseline.owner
    begin
      owner.define_method(name,&replacement)
      now=probe.public_method(name)
      raise unless now.owner.equal?(owner) && now.arity==baseline.arity && !good.call
      controls<<[cls.name,name,now.arity]
    ensure
      owner.define_method(name,original)
    end
    raise unless good.call
  end
end
raise unless controls.size==22
File.write("#{dir}/probe_identity.json",JSON.pretty_generate(controls))
