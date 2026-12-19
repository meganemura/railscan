require_relative "callback_chain"
def derive(src)
  t = Prism.parse("@result = "+src)
  raise unless t.success?
  proxy = "::Row::ActiveRecord_Associations_CollectionProxy"
  relation = "::Row::ActiveRecord_Relation"
  c = {
    ["Model","instance","rows"]=>{types:[proxy]},
    ["Model","instance","first"]=>{types:[proxy]},
    ["Model","instance","unknown"]=>{types:[proxy,"untyped"]},
    [proxy.delete_prefix("::"),"instance","active"]=>{types:[relation]},
    [relation.delete_prefix("::"),"instance","find_by"]=>{types:["::Row?"]}
  }
  CallbackChain.chain(t.value.statements.body.first,:@model,"::Model",c)&.first
end
raise unless derive("@model.rows.active.limit(3)")=="::Row::ActiveRecord_Relation"
raise unless derive("@model.rows.active.find_by(id: 1)")=="::Row?"
raise if derive("@model.first.active")
raise if derive("@model&.rows.active")
raise if derive("@model.unknown.active")
raise if derive("@other.rows.active")
raise if derive("@model.rows.active.limit(input)")
