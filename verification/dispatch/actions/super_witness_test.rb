require_relative "super_witness"
def fixture
  generated=Module.new { def label; "label"; end }
  owner=Class.new { include generated; def label; super; end }
  [owner,generated,SuperWitness.new(owner,owner,:label,generated)]
end
owner,generated,w=fixture
raise unless w.current?(owner)
owner.define_method(:other) { 1 }
raise unless w.current?(owner)
owner.include(Module.new { def label; 1; end })
raise if w.current?(owner)
owner,generated,w=fixture
owner.prepend(Module.new { def label; super; end })
raise if w.current?(owner)
owner,generated,w=fixture
raise if w.current?(Class.new(owner))
owner,generated,w=fixture
generated.module_eval { alias_method :other, :label; undef_method :label }
raise if w.current?(owner)
owner,generated,_=fixture
def replace(mod,v)
  mod.define_method(:label) { v }
end
replace(generated,1)
w=SuperWitness.new(owner,owner,:label,generated)
before=w.report[:methods]
replace(generated,2)
raise unless before==SuperWitness.new(owner,owner,:label,generated).report[:methods]
raise if w.current?(owner)
raise unless w.reason==:definition_changed
owner,generated,w=fixture
owner.send(:private,:label)
raise if w.current?(owner)
raise unless w.reason==:visibility_changed
owner,generated,_=fixture
generated.module_eval { def alt; 2; end; alias_method :label,:alt }
raise if SuperWitness.new(owner,owner,:label,generated).current?(owner)
puts "super observations OK"
