# frozen_string_literal: true
require_relative "invoked_self"
module ChainStep
  def advance
    to_s
    self
  end
  def maybe(flag)
    return nil if flag
    self
  end
end
class RootStep
  include ChainStep
end
class OneStep < RootStep; end
class TwoStep < RootStep; end
one,two = OneStep.new,TwoStep.new
a,b = [one,two].map { InvokedSelf.snapshot(_1,:advance) }
raise unless InvokedSelf.current(one,:advance,a)[:receiver] == "OneStep"
raise if InvokedSelf.current(two,:advance,a) || InvokedSelf.snapshot(one,:maybe)
OneStep.define_method(:advance) { nil }
raise if InvokedSelf.current(one,:advance,a) || one.advance
raise unless a.first.call.equal?(one)
raise unless InvokedSelf.current(two,:advance,b)[:receiver] == "TwoStep"
TwoStep.prepend(Module.new { def advance = 1 })
raise if InvokedSelf.current(two,:advance,b)
puts "two receiver witnesses; override and prepend invalidate separately"
