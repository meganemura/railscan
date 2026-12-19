# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A def that touches a collection other code changes keeps its result's
# type only where the values it ends with or returns cannot carry the
# collection; the cases also run with SIGFACTORY_RESULT_FLOW=1.
SEED = "class Box\n  def initialize = @items = [1]\n  def add(x) = @items << x\n"
CASES = [
  ["RF1 ends with an unrelated value", "#{SEED}  def counted(x)\n    @items << x\n    3 + 4\n  end\nend\n", "Box.new.counted(\"s\")", "Box#counted"],
  ["RF2 ends with a local copied from it", "#{SEED}  def copied\n    copy = @items.map { _1 }\n    copy.last\n  end\nend\n", "b = Box.new; b.add(\"s\"); b.copied", "Box#copied"],
  ["RF3 ends with a block that reads it", "#{SEED}  def blocked = [0].map { @items.last }.first\nend\n", "b = Box.new; b.add(\"s\"); b.blocked", "Box#blocked"],
  ["RF4 returns it early", "#{SEED}  def early(x)\n    return @items.last if x\n    5\n  end\nend\n", "b = Box.new; b.add(\"s\"); b.early(true)", "Box#early"],
  ["RF5 ends with a self call that reads it", "#{SEED}  def outer\n    @items.size\n    inner\n  end\n  def inner = @items.last\nend\n", "b = Box.new; b.add(\"s\"); b.outer", "Box#outer"],
  ["RF6 ends with a local from a multiple write", "#{SEED}  def split\n    a, b = @items.last, 0\n    a\n  end\nend\n", "b = Box.new; b.add(\"s\"); b.split", "Box#split"],
  ["RF7 ends with yield", "#{SEED}  def given\n    @items.size\n    yield @items.last\n  end\nend\n", "b = Box.new; b.add(\"s\"); b.given { _1 }", "Box#given"],
  ["RF8 ends with a send by name", "#{SEED}  def named(n)\n    @items.size\n    send(n)\n  end\n  def last = @items.last\nend\n", "b = Box.new; b.add(\"s\"); b.named(:last)", "Box#named"],
  ["RF9 ends with a local written in a branch", "#{SEED}  def branched(x)\n    v = 1\n    v = @items.last if x\n    v\n  end\nend\n", "b = Box.new; b.add(\"s\"); b.branched(true)", "Box#branched"],
  ["RF10 ends with an ivar written from it", "#{SEED}  def held\n    @copy = @items.last\n    @copy\n  end\nend\n", "b = Box.new; b.add(\"s\"); b.held", "Box#held"],
  ["RF11 ends with a rescue variable", "#{SEED}  def rescued\n    raise @items.last.to_s\n  rescue => e\n    e\n  end\nend\n", "Box.new.rescued", "Box#rescued"],
  ["RF12 ends with an operator write of a local", "#{SEED}  def summed\n    t = 0\n    t += @items.last\n    t\n  end\nend\n", "b = Box.new; b.add(2.5); b.summed", "Box#summed"]
].freeze
