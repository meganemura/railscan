require "prism"
require_relative "wb_reader_path"
attr={"name"=>"title","reads"=>"::String"}
assoc={"name"=>"client","macro"=>"belongs_to","model"=>"B"}
models={"A"=>{"attributes"=>[attr],"associations"=>[assoc]},"B"=>{}}
check=lambda do |source,type|
  tree=Prism.parse(source)
  raise source unless tree.success? && ReaderPath.prove(tree.value.statements.body.first,"A",models)&.first==type
end
check.call('title.parameterize.presence || "-"',"::String")
check.call('title.parameterize.presence || nil',nil)
check.call('self.slug = title.parameterize',"::String")
check.call('self&.slug = title.parameterize',nil)
attr["reads"]="untyped"
check.call('self.slug = title.parameterize',nil)
check.call('self.client == arg',"bool")
assoc["held"]=true
check.call('self.client == arg',nil)
check.call('other.client == arg',nil)
