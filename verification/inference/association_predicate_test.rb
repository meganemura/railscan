# frozen_string_literal: true
require_relative "association_predicate"
def check(expr,nullable="::ActiveSupport::TimeWithZone?")
  src = "module Example; LIMIT = 2.hours; def stale?; #{expr}; end; end"
  defs = Prism.parse(src).value.statements.body.first.body.body
  proxy = "::Item::ActiveRecord_Associations_CollectionProxy"
  index = {}
  q = [defs.last]
  q.each do |n|
    q.concat(n.compact_child_nodes)
    next unless Prism::CallNode === n
    value = {items:["::List#items",proxy],last:[proxy+"#last","(::Item | nil)"]}[n.name]
    index[[n.location.start_offset,n.location.end_offset,n.name.to_s]] = value
  end
  c = {["List","instance","items"]=>{},[proxy.delete_prefix("::"),"instance","last"]=>{},
    ["Item","instance","at"]=>{types:["::ActiveSupport::TimeWithZone"]},
    ["Item::_Unsaved","instance","at"]=>{types:[nullable]}}
  AssociationPredicate.derive(defs.last,defs,index,c)
end
s = "items.empty? || items.last.at.before?(LIMIT.ago)"
raise unless check(s)
raise if check(s,"untyped")
["last&.at","last.at&","last(2).at"].each { |alt| raise if check(s.sub("last.at",alt)) }
raise if check(s.sub("||","&&"))
raise if check(s.sub("LIMIT","OTHER"))
raise if check(s.sub("before?","compare"))
