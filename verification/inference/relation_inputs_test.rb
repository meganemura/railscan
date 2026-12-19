# frozen_string_literal: true
require_relative "relation_inputs"

def edge(first,second)
  {args:[first,second].map { |m| {type:m,association:{"model"=>m.split("::").first}} }}
end
a = edge("X::Proxy","Y::Proxy")
b = edge("X::Relation","Y::Relation")
raise unless RelationInputs.join([a,b]) == ["(X::Proxy | X::Relation)","(Y::Proxy | Y::Relation)"]
raise unless RelationInputs.join([a,a]) == ["X::Proxy","Y::Proxy"]
raise if RelationInputs.join([a,nil])
raise if RelationInputs.join([a,edge("Y::Proxy","X::Proxy")])
raise if RelationInputs.join([a,{args:[nil,nil]}])
raise if RelationInputs.join([])
puts "relation inputs OK"
