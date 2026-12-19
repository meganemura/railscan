# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A name on Kernel's list that the text makes mean tap or yield before the write.
GT = "  def get = @x\nend\n"
Q_ = ->(body, extra = "", pre = "") { "#{pre}class Q\n#{extra}  def initialize\n#{body}    @x = 1\n  end\n" + GT }
CASES = [
  ["L1 alias puts tap", Q_.("    puts { $seen = _1.get }\n", "  alias puts tap\n"), "Q.new; $seen", "Q#get"],
  ["L2 alias_method :print, :then", Q_.("    print { $seen = _1.get }\n", "  alias_method :print, :then\n"), "Q.new; $seen", "Q#get"],
  ["L3 Kernel reopened srand yields self", Q_.("    srand { $seen = _1.get }\n", "", "module Kernel\n  def srand(*) = yield(self)\nend\n"), "Q.new; $seen", "Q#get"],
  ["L4 prepended anonymous module", Q_.("    warn { $seen = _1.get }\n", "  prepend(Module.new { def warn(*) = yield(self) })\n"), "Q.new; $seen", "Q#get"],
  ["L5 define_method format", Q_.("    format { $seen = _1.get }\n", "  define_method(:format) { |*, &b| b.(self) }\n"), "Q.new; $seen", "Q#get"],
  ["L6 Object reopened rand", Q_.("    $seen = rand.get\n", "", "class Object\n  def rand = self\nend\n"), "Q.new; $seen", "Q#get"],
  ["L7 included module from const_get", Q_.("    sleep { $seen = _1.get }\n", "  include Object.const_get(:Y)\n", "module Y\n  def sleep(*) = yield(self)\nend\n"), "Q.new; $seen", "Q#get"],
  ["L8 method_missing not used for Kernel", Q_.("    $seen = srand.class\n"), "Q.new; 1", "Q#get"],
  ["L9 lambda returns self", Q_.("    $seen = lambda { self }.().get\n"), "Q.new; $seen", "Q#get"],
  ["L10 loop break self", Q_.("    $seen = loop { break self }.get\n"), "Q.new; $seen", "Q#get"],
  ["L11 Array(self) identity", Q_.("    $seen = Array(self).first.get\n"), "Q.new; $seen", "Q#get"],
]
