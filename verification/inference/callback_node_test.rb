require_relative "callback_node"
require "rails-html-sanitizer"
class TraceNode < Rails::HTML::PermitScrubber
  attr_reader :events
  def initialize
    super
    @events = []
    self.tags = ["p"]
    self.attributes = ["title"]
  end
  %i[scrub keep_node? scrub_attributes].each do |name|
    define_method(name) do |node|
      @events << [name,node.class]
      raise unless node.is_a?(Nokogiri::XML::Node)
      raise unless node.attribute_nodes.all? { _1.is_a?(Nokogiri::XML::Attr) }
      super(node)
    end
  end
end
probe = TraceNode.new
Loofah.fragment('<p title="a">text</p><div>more</div>').scrub!(probe)
p probe.events.map(&:first).tally
raise unless probe.events.map(&:first).uniq.size==3
def check(body,other="")
  src = "class Derived; def scrub(x); super.tap { #{body} }; end; private; def visit(y); end; end"
  t = Prism.parse(src)
  raise unless t.success?
  CallbackNode.derive(t.value.statements.body.first,[src,other])[:visit]
end
raise unless check("visit(x) if x.element?")
raise if check("visit(x) if x.element?","visit(nil)")
raise if check("visit(x) if other.element?")
raise if check("x=nil; visit(x) if x.element?")
raise if check("visit(other) if x.element?")
puts "callback tests OK"
def exit_type(body)
  tree = Prism.parse("def f(x); x.attribute_nodes.each { |a| #{body} }; end")
  raise unless tree.success?
  CallbackNode.array_exit(tree.value.statements.body.first,:x)
end
raise unless exit_type("next if a.name.empty?")==CallbackNode::ATTRS
raise if exit_type("break 1") || exit_type("return nil")
