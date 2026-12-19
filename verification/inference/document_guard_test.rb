require_relative "document_guard"

def parse_method(text)
  ast = Prism.parse(text)
  raise unless ast.success?
  ast.value.statements.body.first
end

src = <<~SRC
  def load_doc(text)
    obj = JSON.parse(text)
    if obj.is_a?(Hash)
      obj
    else
      raise TypeError
    end
  rescue JSON::ParserError
    raise TypeError
  end
SRC
raise unless DocumentGuard.parser(parse_method(src))==:text
["JSON.parse(text, symbolize_names: true)", "JSON.load(text)", "JSON.parse(text, object_class: Custom)"].each do |other|
  raise if DocumentGuard.parser(parse_method(src.sub("JSON.parse(text)",other)))
end
raise if DocumentGuard.parser(parse_method(src.gsub("raise TypeError","nil")))
raise if DocumentGuard.parser(parse_method(src.sub("Hash","Array")))
use = "def run; obj = load_doc(fetch); validate(obj); end"
raise unless DocumentGuard.flow(parse_method(use),:load_doc,:fetch).last.one?
raise if DocumentGuard.flow(parse_method(use.sub("validate","obj = external; validate")),:load_doc,:fetch)
obj = JSON.parse('{"mixed":[null,false,1,1.25,{"v":"a"}]}')
raise unless obj["mixed"].map(&:class)==[NilClass,FalseClass,Integer,Float,Hash]
