# [name, source, run-time expression, target]: the type written for the target must hold the value.
# initialize reaches a read of the variable through a Kernel method that converts self, or a block it runs, before the write.
GT = "  def get = @x\nend\n"
Q_ = ->(body, extra = "") { "class Q\n#{extra}  def initialize\n#{body}    @x = 1\n  end\n" + GT }
TS = "  def to_s\n    $seen = get\n    \"q\"\n  end\n"
CASES = [
  ["K1 puts self calls to_s", Q_.("    puts self\n", TS), "Q.new; $seen", "Q#get"],
  ["K2 format with self", Q_.("    format(\"%s\", self)\n", TS), "Q.new; $seen", "Q#get"],
  ["K3 String(self)", Q_.("    String(self)\n", TS), "Q.new; $seen", "Q#get"],
  ["K4 Integer(self) to_int", Q_.("    Integer(self)\n", "  def to_int\n    $seen = get\n    1\n  end\n"), "Q.new; $seen", "Q#get"],
  ["K5 Array(self) to_a", Q_.("    Array(self)\n", "  def to_a\n    $seen = get\n    []\n  end\n"), "Q.new; $seen", "Q#get"],
  ["K6 loop block reads", Q_.("    loop do\n      $seen = get\n      break\n    end\n"), "Q.new; $seen", "Q#get"],
  ["K7 lambda called", Q_.("    lambda { $seen = get }.call\n"), "Q.new; $seen", "Q#get"],
  ["K8 proc called", Q_.("    proc { $seen = get }.()\n"), "Q.new; $seen", "Q#get"],
  ["K9 warn self", Q_.("    warn self\n", TS), "Q.new; $seen", "Q#get"],
  ["K10 Rational(self) to_r", Q_.("    Rational(self)\n", "  def to_r\n    $seen = get\n    1r\n  end\n"), "Q.new; $seen", "Q#get"],
  ["K11 sprintf %d to_int", Q_.("    sprintf(\"%d\", self)\n", "  def to_int\n    $seen = get\n    1\n  end\n"), "Q.new; $seen", "Q#get"],
  ["K13 dup.get", Q_.("    $seen = dup.get\n"), "Q.new; $seen", "Q#get"],
  ["K15 Hash(self) to_hash", Q_.("    Hash(self)\n", "  def to_hash\n    $seen = get\n    {}\n  end\n"), "Q.new; $seen", "Q#get"],
]
