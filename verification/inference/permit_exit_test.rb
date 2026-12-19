require_relative "permit_exit"
require "action_controller"

def infer(expr)
  tree = Prism.parse("def read; #{expr}; end")
  raise unless tree.success?
  PermitExit.derive(tree.value.statements.body.first)
end

raise unless infer("params.require(:item).permit(:a)")[:route] == :require
raise unless infer("params.fetch(:item, {}).permit(:a).with_defaults(a: fallback)")[:defaults]
["params.fetch(:x, []).permit(:a)", "params.require(:x)&.permit(:a)",
 "params.permit(:a).to_h", "other.params.permit(:a)", "params.permit(:a).with_defaults(a: (return nil if bad))"].each do |expr|
  raise expr if infer(expr)
end
klass = ActionController::Parameters
[nil, false, 1, "s", [], {}, {a: false}, {a: nil}].each do |item|
  params = klass.new(item:)
  begin
    permitted = params.fetch(:item, {}).permit(:a)
    raise unless Hash === item && klass === permitted.with_defaults(a: nil)
  rescue NoMethodError => e
    raise unless e.name == :permit && !(Hash === item)
  end
end
foreign = Object.new
def foreign.permit(*) = 42
raise unless klass.new(item: foreign).require(:item).permit(:a) == 42
puts "permit exit OK"

def projected(source, methods = [])
  tree = Prism.parse(source)
  raise unless tree.success?
  model = {"name"=>"Entry", "superclass"=>"ActiveRecord::Base", "defined_methods"=>methods}
  PermitExit.enum_for(:project, tree.value.statements.body, [model]).map { |fn, _, type| [fn.name, type] }
end

flow = "def attrs; params.fetch(:item, {}).permit(:a); end; def build; Entry.new(attrs); end"
raise unless projected(flow) == [[:build, "::Entry"]]
raise unless projected(flow, [{"singleton"=>true,"name"=>"new"}]).empty?
raise unless projected(flow.sub("Entry.new(attrs)", "Entry.new(attrs) { return nil }")).empty?
raise unless projected(flow.sub("permit(:a)", "permit(:a).to_a")).empty?
puts "constructor propagation OK"

def filter(body)
  tree = Prism.parse("def keep(p, *keys); p.reject { |k,v| #{body} }; end")
  raise unless tree.success?
  FilterExit.preserves?(tree.value.statements.body.first)
end
raise unless filter("keys.include?(k)")
raise if filter("break 42") || filter("return nil")
raise unless klass.new(a: 1).permit(:a).reject { false }.is_a?(klass)
raise unless klass.new(a: 1).permit(:a).reject { break 42 } == 42

defs = Prism.parse(<<~SRC).value.statements.body
  def build
    @entry = make
  end
  def make
    raise NotImplementedError.new "abstract"
  end
SRC
spaces = %w[A B].map { {"name"=>_1, "superclass"=>"Parent"} }
evidence = %w[A B].map { {key:[_1,"instance","make"], after:"() -> ::#{_1}", origin:{fields:{via: :attrs}}} }
join = -> { InheritedExit.union(defs.first, defs, "Parent", spaces, evidence) }
raise unless join.call.first == "(::A | ::B)"
spaces << {"name"=>"C", "superclass"=>"Parent"}
raise if join.call
spaces.last["superclass"] = "B"
raise if join.call
puts "filter and inherited exit OK"
