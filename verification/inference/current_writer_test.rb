require_relative "current_writer"
def match(src)
  t = Prism.parse("def item=(x); #{src}; end")
  raise unless t.success?
  CurrentWriter.setter(t.value.statements.body.first,"item")
end
src = "super(x); if x.present?; self.other = item.value; end"
raise unless match(src)==["x","other=","value"]
raise if match(src.sub("super(x)","super(nil)"))
raise if match(src.sub("item.value","another.value"))
raise if match(src.sub("; end","; else; 4; end"))
if defined?(ActiveSupport::Delegation)
  class ExampleWriter
    def self.instance = @instance ||= new
    def item=(v)
      @item = v
      :result
    end
    ActiveSupport::Delegation.generate(singleton_class, [:item=],to: :instance,as: self,nilable:false)
  end
  raise unless ExampleWriter.instance.public_send(:item=,:input)==:result
  raise unless ExampleWriter.public_send(:item=,:input)==:input
end
