require_relative "merge_keys"
require "action_controller"
def infer(exp)
  t = Prism.parse("def base; { title: model.model_name.human };end;def final; #{exp};end")
  raise unless t.success?
  a,b = t.value.statements.body
  MergeKeys.shape(b,{base:a})
end
expr = 'base.merge params.fetch(:entry, {}).permit(:title)'
raise unless infer(expr)[:result].include?('?"title"')
raise if infer(expr.sub("title","other"))
raise if infer(expr.sub("merge","merge!"))
raise if infer(expr.sub("permit","require"))
[nil,"s",false,2,3.1,[],{}].each do |v|
  data = ActionController::Parameters.new(entry:{title:v})
  m = {title:"fallback"}.merge(data.fetch(:entry,{}).permit(:title))
  raise unless m[:title]=="fallback"
  raise unless v.is_a?(Array) || v.is_a?(Hash) ? !m.key?("title") : m.fetch("title")==v
end
puts "merge tests OK"
