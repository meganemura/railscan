require_relative "record_owner"
def check(expr,c)
  tree = Prism.parse("def predicate; #{expr}; end")
  raise unless tree.success?
  RecordOwner.prove(tree.value.statements.body.first,"Item",c)
end
time = "::ActiveSupport::TimeWithZone"
c = {["Item","instance","expiry"]=>{types:[time]}}
raise if check("expiry < Time.current",c)
c[["Item::_Unsaved","instance","expiry"]] = {types:[time+"?"]}
raise unless check("expiry < Time.current",c)
raise if check("expiry < other",c)
raise if check("expiry&.present?",c)
raise if check("expiry == 'pending'",c)
c[["Item::_Record","instance","expiry"]] = {types:["untyped"]}
raise if check("expiry < Time.current",c)
