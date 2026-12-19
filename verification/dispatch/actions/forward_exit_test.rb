require_relative "forward_exit"

def parse(s)
  tree=Prism.parse(s)
  raise unless tree.success?
  tree.value.statements.body.first
end
wrapper="def self.apply(id:, ip:); Sink.write(id:, ip:); end"
edge=[[{namespace:"Sink",name: :write}]]
raise unless forward(parse(wrapper),edge)
raise if forward(parse(wrapper),edge*2)
raise if forward(parse(wrapper.sub("id:, ip:); end","id: ip, ip:); end")),edge)
writer="def write(fields); @vars=fields; end"
raise unless identity(parse(writer))==:@vars
raise if identity(parse(writer.sub("=fields","=fields.keys")))
delegate="def write(*args); return unless active?; current.write(*args); end"
raise unless delegation(parse(delegate))
raise if delegation(parse(delegate.sub("return","return false")))
class Sink
  def self.write(*args)
    return unless @active
    @current.write(*args)
  end
  def self.enable(current)
    @active=true
    @current=current
  end
end
klass=Class.new
klass.class_eval(wrapper)
args={id:nil,ip:"localhost"}
raise unless klass.apply(**args).nil?
target=Class.new
target.class_eval(writer)
Sink.enable(target.new)
raise unless klass.apply(**args)==args
# A different accessor target breaks identity even when the delegate is unchanged.
target.class_eval(writer.sub("=fields","=fields.keys"))
raise unless klass.apply(**args)==args.keys
