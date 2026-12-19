# [name, source, run-time expression, target]: the type written for the target must hold the value.
# initialize hands self to a block or a call before it writes the variable, and the block reads it.
GT = "  def get = @x\nend\n"
CASES = [
  ["A1 self.tap reads before write", "class Q\n  def initialize\n    self.tap { $seen = _1.get }\n    @x = 1\n  end\n" + GT, "Q.new; $seen", "Q#get"],
  ["A2 self.then reads before write", "class Q\n  def initialize\n    self.then { $seen = _1.get }\n    @x = 1\n  end\n" + GT, "Q.new; $seen", "Q#get"],
  ["A7 self.itself.get", "class Q\n  def initialize\n    $seen = self.itself.get\n    @x = 1\n  end\n" + GT, "Q.new; $seen", "Q#get"],
  ["A8 self.then(&:get)", "class Q\n  def initialize\n    $seen = self.then(&:get)\n    @x = 1\n  end\n" + GT, "Q.new; $seen", "Q#get"],
]
