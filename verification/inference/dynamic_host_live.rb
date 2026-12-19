# frozen_string_literal: true
require "factory_bot"
require "json"

def table(file)
  JSON.parse(File.read(file)).to_h { |r| [r.values_at("owner","name","singleton"),r["type"]] }
end
deltas = ARGV.each_slice(2).map do |before,after|
  prior,current = table(before),table(after)
  raise unless prior.size == current.size && prior.keys == current.keys
  current.select { |k,t| !prior[k] && t && !t.include?("untyped") }
end
raise unless deltas.uniq.size == 1 && deltas.first.size == 11
expected = deltas.first
observed = Hash.new { |h,k| h[k] = [] }
check = lambda do |object,name,*args|
  key = ["::"+object.class.name,name.to_s,false]
  type = expected.fetch(key)
  value = object.__send__(name,*args)
  ok = type.split(" | ").any? do |arm|
    case arm
    when "nil" then value.nil?
    when "bool" then value.equal?(true) || value.equal?(false)
    else Object.const_get(arm) === value
    end
  end
  raise [key,type,value.class].inspect unless ok
  observed[key] << value.class.name
end
list = FactoryBot::AttributeList.new(:probe)
%i[associations transient non_transient].each { check.call(list,_1) }
attr = Struct.new(:name).new(:title)
check.call(list,:ensure_attribute_not_defined!,attr)
check.call(list,:ensure_attribute_not_self_referencing!,attr)
check.call(FactoryBot::CallbacksObserver.new([],nil),:completed?,Object.new,Object.new)
definition = FactoryBot::Definition.new(:probe)
2.times { check.call(definition,:expand_enum_traits,Object) }
check.call(definition,:attributes)
seq = FactoryBot::Sequence.new(:counter)
check.call(seq,:has_name?,:counter)
check.call(seq,:has_name?,:other)
check.call(seq,:reset_original_value,1)
check.call(FactoryBot::Trait.new(:demo),:definition)
raise unless observed.keys.sort_by(&:inspect) == expected.keys.sort_by(&:inspect)
p [expected.size,observed.size,observed.values.sum(&:size)]
