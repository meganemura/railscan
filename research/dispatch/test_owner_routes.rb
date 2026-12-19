module FixtureRoute
  def select_input(value) = value.class
end
module BrowserRoute
  def select_input(value, optional="") = [value.class,optional.class]
end
base=Class.new {include FixtureRoute}
child=Class.new(base) {include BrowserRoute}
raise unless child.instance_method(:select_input).owner==BrowserRoute
raise unless base.instance_method(:select_input).owner==FixtureRoute
override=Module.new {def select_input(value) = super(value)}
child.prepend(override)
raise unless child.instance_method(:select_input).owner==override
raise unless child.new.select_input("x")==[String,String]
raise unless base.new.select_input(:x)==Symbol
puts "same result despite changed owner"
