require_relative "render_class_flow"
src = '<%= create entry, Note do %>title<% end %>'
def partial(s)
  RenderClassFlow.partial(s,%w[Note Film])
end
raise unless partial(src+src.sub("Note","Film"))==["create","entry",%w[Note Film]]
raise if partial(src.sub("Note","Unknown"))
raise if partial(src.sub("Note","Note.new"))
raise if partial(src+src.sub("entry","other"))
raise if partial(src.sub("title","<% entry = nil %>"))
def callback(before,action)
  tree = Prism.parse("class C; def set; #{before}; end; def show; #{action}; end; end")
  raise unless tree.success?
  RenderClassFlow.callback(tree.value.statements.body.first,"set","@item","show")
end
raise unless callback("@item = items.find(id)","@item")
raise if callback("@item = items.find(id) if ok","@item")
raise if callback("@item = items.find(id)","@item ||= other")
raise if callback("@item = items&.find(id)","@item")
