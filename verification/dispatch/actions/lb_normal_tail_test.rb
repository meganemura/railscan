require_relative "lb_normal_tail"
def trial(expr,target,hold=[])
  ast=Prism.parse("def f; "+expr+"; end")
  raise unless ast.success?
  body=ast.value.statements.body.first.body
  n=body.body.last
  l=n.location
  e=n.block ? n.closing_loc : l
  c={"method_name"=>n.name.to_s,"start"=>{"line"=>l.start_line,"column"=>l.start_column},
    "end"=>{"line"=>e.end_line,"column"=>e.end_column},"kind"=>"typed","method_decls"=>[target],"return_type"=>"untyped"}
  NormalTail.prove(body,[c],hold,"::Helper")
end
expect="::ActionController::Parameters#expect"
html="::Helper::_View#content_tag"
raise unless trial("params.expect(user: [:id])",expect)
["params.expect(:user)", "params.expect(user: [[:id]])", "params.expect(user: [], post: [:name])",
 "return 1 if bad; params.expect(user: [:id])","params&.expect(user: [:id])"].each{|s|raise s if trial(s,expect)}
raise unless trial("content_tag(:p) { text }",html)
raise if trial("content_tag(:p) { break 3 }",html)
raise if trial("content_tag(:p) { text }",html,["standard_view_content_tag"])
raise if trial("content_tag(:p) { text }","::Other#content_tag")
puts "10 shape and dispatch checks"
