require_relative "controller_fields"
def writes(src)
  t = Prism.parse("class Host; #{src}; end")
  raise unless t.success?
  ControllerFields.writes(t.value,"@items")
end
raise unless writes("def a; @items = 1; end; def b; @items = 2; end").size==2
raise if writes("def a; @items ||= 1; end")
raise if writes("attr_writer :items")
raise if writes("def a; instance_variable_set(field, 1); end")
raise unless writes("def a; @items; end").empty?
ns = {"A"=>{"includes"=>["B"],"superclass"=>"Base"},"B"=>{"includes"=>["C"]},"Base"=>{}}
raise if ControllerFields.ancestors("A",ns)
ns["C"] = {"includes"=>["B"]}
raise unless ControllerFields.ancestors("A",ns).sort==%w[A B Base C]
