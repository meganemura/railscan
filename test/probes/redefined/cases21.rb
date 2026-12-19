# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A def on one object, or a refinement, answers ahead of the class's own def for the calls it reaches.
CLS = "class C\n  def x = 1\nend\n"
CASES = [
  ["R1 refinement used later in the file", CLS + "module R\n  refine(C) { def x = 's' }\nend\nusing R\nclass D\n  def y = C.new.x\nend\n", "D.new.y", "D#y"],
  ["R2 singleton def on a local", CLS + "class D\n  def y\n    o = C.new\n    def o.x = 's'\n    o.x\n  end\nend\n", "D.new.y", "D#y"],
  ["R3 class << on a local", CLS + "class D\n  def y\n    o = C.new\n    class << o\n      def x = 's'\n    end\n    o.x\n  end\nend\n", "D.new.y", "D#y"],
  ["R5 singleton def on an ivar", CLS + "class D\n  def initialize = (@o = C.new)\n  def y\n    def @o.x = 's'\n    @o.x\n  end\nend\n", "D.new.y", "D#y"],
  ["R7 singleton def on self", CLS + "class C\n  def bump = (def self.x = 's'; x)\nend\n", "C.new.bump", "C#bump"],
]
