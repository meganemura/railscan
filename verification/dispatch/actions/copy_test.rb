require_relative "module_copy"

def check(src, expected)
  tree=Prism.parse("module Example; #{src}; end")
  raise unless tree.success?
  fn,_=copied_body(tree.value.statements.body.first,"ok")
  raise src unless (fn && CopiedPredicate.new.derive(fn)&.fetch(:type))==expected
end
check("def ok; true; rescue; false; end; module_function :ok","bool")
check("def ok; true; rescue; nil; end; module_function :ok","bool?")
check("def ok; true; rescue; :unknown; end; module_function :ok",nil)
check("def ok; true; ensure; return 1; end; module_function :ok",nil)
check("def ok; true; end; module_function :ok; def self.ok; 42; end",nil)
check("def ok; true; end; module_function :ok; def ok; 42; end",nil)
check("def ok; self; end; module_function :ok",nil)

mod=Module.new do
  def ok = self
  module_function :ok
  def ok = false
end
raise unless mod.ok.equal?(mod) && Object.new.extend(mod).ok==false

klass=Class.new { attr_accessor :item }
obj=klass.new
token=Object.new
raise unless obj.public_send(:item=,token).equal?(token)
klass.prepend(Module.new { def item=(v); :other; end })
raise unless (obj.item=token).equal?(token) && obj.public_send(:item=,token)==:other
puts "7 copy cases, snapshot/self counterexample, writer override masked by assignment"
