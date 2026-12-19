require_relative "constructor_field"

pair = ["::Sale::_Record#total","::Money"]
facts = {["Sale::_Record","instance","total"]=>{types:["::Money"]}}
raise if ConstructorField.join(pair,facts)
facts[["Sale::_Unsaved","instance","total"]] = {types:["::Money?"]}
raise unless ConstructorField.join(pair,facts).first=="::Money?"
facts.values.last[:types] << "untyped"
raise if ConstructorField.join(pair,facts)

def field(extra="")
  top = Prism.parse("class Box; attr_reader :amount; def initialize(x); @amount = x; end; #{extra}; end").value.statements.body.first
  ConstructorField.field(top)
end
raise unless field==[:x,"amount"]
raise if field("def reset; @amount = nil; end")
raise if field("attr_writer :amount")
raise if field("def reset; @amount ||= 0; end")
