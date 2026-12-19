require_relative "association_input"
def collect(s)
  AssociationInput.collect({"a.rb"=>s},"make","items","name","title","a.rb")
end
raise unless collect('@owner.items.make(name: title); other.make(user: x)').size==1
raise if collect('@owner.items.make(name: title); Other.make(name: nil)')
raise if collect('@owner.items.make(name: title); Other.make(**kw)')
raise if collect('@owner.items.make(name: unknown)')
raise if collect('@owner.items.make(**kw)')
src = 'module Scope; included do; before_action :load; end; def load; @owner=Owner.active.find(params[:id]); end; end'
raise unless AssociationInput.callback(src,"@owner")==["Scope","load","Owner"]
raise if AssociationInput.callback(src.sub(":load",":load, only: :new"),"@owner")
puts "association input tests OK"
