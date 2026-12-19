require_relative "tag_flow"
t = '<% link = item_url(item) %><%= display(link, "a", "b") do %><% end %>'
raise unless TagFlow.args(t,"display",3)=="item_url"
raise if TagFlow.args(t.sub('"b"','other'),"display",3)
raise if TagFlow.args(t.sub("<%=","<% link = other %><%="),"display",3)
raise if TagFlow.args("<% if ok %>"+t.sub("<%=","<% end %><%="),"display",3)
raise if TagFlow.args(t.sub("<% end","<% link, y = other %><% end"),"display",3)
def infer(s)
  tree = Prism.parse("def render(&); #{s}; end")
  raise unless tree.success?
  TagFlow.tag(tree.value.statements.body.first,"define_element :div, code_generator: code_generator")
end
raise unless infer("tag.div(class: 'x', &)")
raise if infer("tag.other")
raise if infer("tag&.div")
raise if infer("return nil if ok; tag.div")
raise if infer("tag.div { break }")
