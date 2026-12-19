# frozen_string_literal: true
require_relative "literal_records"
require "active_support/core_ext/object/inclusion"

def derive(expr)
  tree = Prism.parse("def choices; { label: #{expr} }; end")
  raise expr unless tree.success?
  LiteralRecords.derive(tree.value.statements.body.first)
end
expr = 'params.require(:data)[:label].presence_in(%w[ red blue ]) || "gray"'
raise unless derive(expr) == {"label"=>%w[red blue gray]}
raise if derive(expr.sub("presence_in","presence"))
raise if derive(expr.sub('"gray"',"other"))
raise if derive(expr.sub("%w[ red blue ]","[unknown]"))
raise if derive(expr.sub("params","external"))
raise if derive(expr.split(" || ").first)
[nil,false,12,{},[],["blue"],:red,"other","red","blue"].each do |v|
  actual = v.presence_in(%w[red blue]) || "gray"
  raise unless derive(expr)["label"].include?(actual)
end
puts "literal records OK"
