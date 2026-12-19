require_relative "host_lookup"

entry = {"name"=>"Record","kind"=>"class","includes"=>["Cacheable"],"extends"=>["Cacheable::ClassMethods"]}
raise unless HostLookup.host([entry],"Cacheable")=="Record"
raise if HostLookup.host([entry,entry.merge("name"=>"Other")],"Cacheable")
raise if HostLookup.host([entry.merge("includes"=>[])],"Cacheable")
contracts = {
  ["Record","singleton","find_or_initialize_by"]=>{types:["::Record & ::Record::_Unsaved"]},
  ["Cacheable","instance","refresh"]=>{types:["self | ::Record | nil"]},
  ["Record","singleton","lookup"]=>{types:["::Record | nil"]},
  ["Cacheable","instance","cached?"]=>{types:["bool"]},
  ["Record::_Record","instance","expiry"]=>{types:["::ActiveSupport::TimeWithZone?"]}
}
infer = lambda do |s|
  t = Prism.parse("def read(x); #{s}; end")
  raise unless t.success?
  HostLookup.infer(t.value.statements.body.first,"Cacheable","Record",contracts)&.first
end
src = "if eligible?(x); item = find_or_initialize_by(id:x); if item.valid?; item; else; item.refresh; end; else; lookup(x); end"
raise unless infer.call(src)=="::Record?"
raise if infer.call(src.sub("item.refresh","other.refresh"))
raise if infer.call(src.sub("lookup(x)","return 0"))
raise unless infer.call("cached? && expiry.future?")=="bool"
raise if infer.call("cached? && expiry&.future?")
contracts.values.first[:types] << "nil"
raise if infer.call(src)
