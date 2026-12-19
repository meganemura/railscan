# frozen_string_literal: true
require_relative "unsaved_transport"
deps = []
fresh = {}
%w[A B].each do |owner|
  key = [owner,"singleton","new"]
  type = "::"+owner
  deps << {"key"=>key,"result"=>type}
  e = {"after"=>"() -> "+type,"origin"=>{"fields"=>{"chain"=>[owner,"ApplicationRecord"],"helper"=>{},"via"=>"params"}}}
  result = type+" & "+type+"::_Unsaved"
  fresh[key] = UnsavedTransport.derive(e,{key=>{types:[result,result]}}) or raise
  raise if UnsavedTransport.derive(e,{key=>{types:[result,"untyped"]}})
  raise if UnsavedTransport.derive(e,{key=>{types:[type+" & ::Other::_Unsaved"]}})
end
e = {"after"=>"() -> (::A | ::B)","origin"=>{"fields"=>{"write"=>"@x","dependencies"=>deps,"raise_line"=>1}}}
raise unless UnsavedTransport.join(e,fresh)[:type] == "((::A & ::A::_Unsaved) | (::B & ::B::_Unsaved))"
fresh.delete(deps.first["key"])
raise if UnsavedTransport.join(e,fresh)
