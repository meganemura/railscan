# frozen_string_literal: true
require_relative "keys"
def lower(body)
  ast = Prism.parse("def self.lookup(key); #{body}; end")
  raise unless ast.success?
  Keys.projection(node:ast.value.statements.body.first,params:["key"])
end
raise unless lower("find_by!(key:)")[:forwarded] == "key"
raise unless lower("find_by(name: key)")[:column] == "name"
["find_by(name: other)", "find_by(key: key.to_s)", "find_by(key:, other: true)",
 "other.find_by(key:)", "find_by(key:) { 1 }", "key = nil; find_by(key:)"].each do |bad|
  raise bad if lower(bad)
end
