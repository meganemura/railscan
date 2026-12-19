require "rails-html-sanitizer"
base=Rails::HTML::PermitScrubber
klass=Class.new(base) do
  def scrub_attributes(node)
    return super unless node.name=="frame"
    node.attribute_nodes.each { |a| a.remove }
  end
end
scrubber=klass.new
scrubber.attributes=["style"]
raise unless klass.instance_method(:scrub_attributes).super_method.owner==base
["<frame a='1'/>","<a/>","<a style='color:red'/>"].zip([Array,NilClass,String]).each do |xml,type|
  value=scrubber.scrub_attributes(Nokogiri::XML(xml).root)
  raise unless type===value
  raise unless type!=Array || (value.size==1 && Nokogiri::XML::Attr===value.first)
end
puts "each, missing, assignment OK"
