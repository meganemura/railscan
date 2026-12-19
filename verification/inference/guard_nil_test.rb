# frozen_string_literal: true
require_relative "guard_nil"

src = <<~SOURCE
  def check(flag)
    observe
    if flag == :skip
      observe
      return
    end
    raise ArgumentError if flag
  end
  def verify(flag)
    observe
    unless flag
      raise ArgumentError
    end
  end
  def unknown(flag)
    return flag if flag
    raise if flag
  end
  def explicit_else(flag)
    if flag
      raise
    else
      observe
    end
  end
  def recovered(flag)
    raise if flag
  rescue
    1
  end
SOURCE
klass = Class.new { def observe = 1 }
klass.class_eval(src)
obj = klass.new
nodes = Prism.parse(src).value.statements.body
run = lambda do |fn,owner="Kernel"|
  site = fn.breadth_first_search { |n| Prism::CallNode === n && n.name == :raise }
  fact = {owners:[owner],boot:"test",hold:[],sha:Digest::SHA256.hexdigest(fn.slice)}
  GuardNil.derive(fn,boot:"test",raises:{site.location.start_offset=>fact})
end
raise unless nodes.map { run.call(_1)&.fetch(:type) } == ["nil","nil",nil,nil,nil]
raise unless obj.check(false).nil? && obj.check(:skip).nil? && obj.verify(true).nil?
raise unless obj.unknown(2) == 2 && obj.explicit_else(false) == 1 && obj.recovered(true) == 1
begin
  obj.check(true)
  abort
rescue ArgumentError
end
klass.define_method(:raise) { |*| 1 }
raise unless obj.check(true) == 1 && !run.call(nodes.first,"Override")
puts "guard nil: 2/5"
