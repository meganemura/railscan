require "active_support"
require "active_support/concern"
require "json"
ledger,derived=ARGV.map { JSON.parse(File.read(_1)) }
raise unless ledger["boot"]==derived["boot"]
checks=Hash.new(0)
ledger["orders"].reject { _1["single"] }.each do |order|
  raise unless order["ok"]
  host=order["host"]
  rows=ledger["rows"].select { _1["host"]==host }
  modules=order["chain"].drop(1).to_h do |owner|
    concern=Module.new
    concern.extend(ActiveSupport::Concern)
    rows.each do |r|
      next unless r["owner"].delete_suffix("::ClassMethods")==owner
      target=concern
      if r["single"]
        concern.class_methods {} unless concern.const_defined?(:ClassMethods,false)
        target=concern.const_get(:ClassMethods,false)
      end
      target.define_method(r["name"]) {}
    end
    [owner,concern]
  end
  klass=Class.new
  klass.include(*modules.values)
  raise unless klass.ancestors.select { modules.value?(_1) }==modules.values
  derived["answers"].select { _1["host"]==host && _1["first"]==host }.each { klass.define_method(_1["name"]) {} }
  rows.each do |r|
    name=r["name"]
    if r["single"]
      expected=modules.fetch(r["owner"].delete_suffix("::ClassMethods")).const_get(:ClassMethods,false)
      raise unless klass.method(name).owner==expected
      checks[:class_methods]+=1
    else
      answer=derived.fetch("answers").find { _1["host"]==host && _1["name"]==name }
      first=answer["first"]==host ? klass : modules.fetch(answer["first"])
      raise unless klass.instance_method(name).owner==first
      checks[:instance]+=1
    end
  end
  shadow=Module.new
  shadow.extend(ActiveSupport::Concern)
  rows.each do |r|
    if r["single"]
      shadow.class_methods { define_method(r["name"]) {} }
    else
      shadow.define_method(r["name"]) {}
    end
  end
  klass.prepend(shadow)
  rows.each do |r|
    if r["single"]
      raise unless klass.method(r["name"]).owner==shadow.const_get(:ClassMethods,false)
    else
      raise unless klass.instance_method(r["name"]).owner==shadow
    end
    checks[:invalidated]+=1
  end
end
p checks
