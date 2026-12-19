# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A runner reached through a symbol proc, a rebound method object, or a compiled sequence.
BOX = "class Box\n  def x = 1\nend\n"
CASES = [
  ["CX1 Symbol#to_proc of define_method", BOX + ":define_method.to_proc.call(Box, :x) { \"s\" }\n", "Box.new.x", "::Box#x"],
  ["CX4 ISeq eval", BOX + "RubyVM::InstructionSequence.compile(\"class Box; def x = 's'; end\").eval\n", "Box.new.x", "::Box#x"],
  ["CX7 Method#unbind bind_call on Box", BOX + "class Other; end\nOther.method(:define_method).unbind.bind_call(Box, :x) { \"s\" }\n", "Box.new.x", "::Box#x"],
]
