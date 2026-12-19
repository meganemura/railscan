# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A Kernel name made to yield or return self by forms other than a plain def or alias.
GT = "  def get = @x\nend\n"
Q_ = ->(body, extra = "", pre = "") { "#{pre}class Q\n#{extra}  def initialize\n#{body}    @x = 1\n  end\n" + GT }
CASES = [
  ["N1 alias_method with strings", Q_.("    puts { $seen = _1.get }\n", "  alias_method \"puts\", \"tap\"\n"), "Q.new; $seen", "Q#get"],
  ["N2 computed alias_method name", Q_.("    print { $seen = _1.get }\n", "  alias_method :\"pr#{[:int].first}\", :tap\n"), "Q.new; $seen", "Q#get"],
  ["N3 Object prepend anonymous module", Q_.("    $seen = rand.get\n", "", "Object.prepend(Module.new { def rand = self })\n"), "Q.new; $seen", "Q#get"],
  ["N4 refinement of Kernel", Q_.("    $seen = srand.get\n", "", "module R\n  refine Kernel do\n    def srand = self\n  end\nend\nusing R\n"), "Q.new; $seen", "Q#get"],
  ["N5 Kernel.module_eval string", Q_.("    $seen = sleep.get\n", "", "Kernel.module_eval(\"def sleep(*) = self\")\n"), "Q.new; $seen", "Q#get"],
  ["N6 instance_method bind on tap", Q_.("    warn { $seen = _1.get }\n", "  define_method(:warn, Kernel.instance_method(:tap))\n"), "Q.new; $seen", "Q#get"],
  ["N7 include module with alias", Q_.("    format { $seen = _1.get }\n", "  include(Module.new { alias_method :format, :tap })\n"), "Q.new; $seen", "Q#get"],
  ["N8 raise redefined yields self", Q_.("    raise { $seen = _1.get }\n", "  def raise(*) = yield(self)\n"), "Q.new; $seen", "Q#get"],
  ["N9 fail aliased to then", Q_.("    $seen = fail { _1 }.get\n", "  alias fail then\n"), "Q.new; $seen", "Q#get"],
  ["N10 Object instance_eval def", Q_.("    $seen = rand.get\n", "", "Object.class_eval { define_method(:rand) { self } }\n"), "Q.new; $seen", "Q#get"],
]
