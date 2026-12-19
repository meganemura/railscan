require_relative "temporary_reader"

def infer(expr="3.times.map { 1 }.join",mid="",extra="")
  src = "class A; attr_accessor :temp; class << self; def make; #{expr}; end; end; def save; temp=self.class.make; #{mid}; self.temp = temp if ready; end; end"
  tree = Prism.parse(src)
  raise unless tree.success?
  cls = tree.value.statements.body.first
  fn = cls.body.body[1].body.body.first
  proof = TemporaryReader.producer(fn,{}) or return
  TemporaryReader.flow(cls,:temp,{make:proof},[src,extra])
end
raise unless infer.fetch(:nil_before_write)
raise if infer("3.times.map { break x }.join")
raise if infer("n.times.map { 1 }.join")
raise if infer("3.times.map { 1 }.join","temp=0")
raise if infer("3.times.map { 1 }.join","","obj.temp=nil")
raise if infer("3.times.map { 1 }.join","","@temp=val")
puts "temporary reader OK"
