require "prism"
require_relative "wb_join_path"
models={"A"=>{"associations"=>[{"name"=>"b","model"=>"B","macro"=>"belongs_to"}]},"B"=>{}}
check=lambda do |src,expected|
  tree=Prism.parse(src)
  raise unless tree.success?
  paths=JoinPath.paths(tree.value.statements.body.first,"A",models)
  raise src unless paths&.map { _1[:type] }==expected
end
check.call("if ready; update_column :a, 1; end",%w[bool nil])
check.call("if ready; !flag; else; unknown; end",nil)
check.call("b&.update_column :a, 1",%w[bool nil])
check.call("other&.update_column :a, 1",nil)
models["A"]["associations"].first["held"]=true
check.call("b&.update_column :a, 1",nil)
