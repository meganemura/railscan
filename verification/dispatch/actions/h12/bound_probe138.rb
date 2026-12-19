require "nokogiri"
def paths(fragment)
  parsed = Nokogiri::HTML5.fragment(fragment)
  index = parsed.children.find_index { |node| node.name == "a" }
  if index != 0
    parsed.children.first.text
    raise if parsed.children.first.nil?
  end
  if index != parsed.children.count - 1
    raise if parsed.children.last.nil?
    parsed.children.last.text
  end
end
["<a>link</a>", "x<a></a>y","<a></a>x", "x", "<span></span>"].each { |s| paths(s) }
begin
  paths("")
  raise
rescue NoMethodError => e
  raise unless e.receiver.nil? && e.name == :text
end
doc = Nokogiri::HTML5.fragment("<a></a>")
raise if doc.children.first.nil?
doc.children.first.unlink
raise unless doc.children.last.nil?
