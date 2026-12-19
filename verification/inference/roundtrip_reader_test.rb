require_relative "roundtrip_reader"
src = <<~'SOURCE'
  class Box
    attr_reader :value
    def initialize(value)
      @value = value
    end
    def wrap
      self.class.codec.generate(@value, purpose: :demo)
    end
    def self.read(input)
      new codec.verify(input, purpose: :demo)
    end
  end
SOURCE
def infer(src)
  tree = Prism.parse(src)
  raise unless tree.success?
  RoundtripReader.shape(tree.value.statements.body.first)
end
raise unless infer(src)==%w[value wrap codec demo read]
raise if infer(src.sub(":demo",":other"))
raise if infer(src.sub("attr_reader","attr_accessor"))
raise if infer(src.sub("def wrap","def change; @value = nil; end; def wrap"))
raise if infer(src.sub("new codec","new(nil); new codec"))
template = '<% link = item_url(item) %><%= display(link) %>'
raise unless RoundtripReader.template(template,"display")=="item_url"
raise if RoundtripReader.template(template.sub("<%=","<% link = nil %><%="),"display")
raise if RoundtripReader.template(template.sub("item_url","external"),"display")
raise if RoundtripReader.template("<% if ok %><% link = item_url(item) %><% end %><%= display(link) %>","display")
raise unless RoundtripReader.template("<% if ok %>#{template}<% end %>","display")=="item_url"
raise if RoundtripReader.template(template.sub("<%=","<% mutate { link, other = pair } %><%="),"display")
raise if RoundtripReader.template(template.sub("<%=","<% mutate { link.gsub!('x','y') } %><%=").sub("item_url(item)","item_url(item) if ok"),"display")
