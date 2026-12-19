# [name, source, run-time expression, target]: the type written for the target must hold the value.
# An attribute writer of a plain class that no checked code calls stores
# nothing; the cases also run with SIGFACTORY_CLOSED_WORLD=1 and
# SIGFACTORY_WRITER_CALLS=1.
BOX = "class Box\n  attr_accessor :size\n  def initialize = @size = 1\nend\n"
CASES = [
  ["WC1 no call", "#{BOX}", "Box.new.size", "Box#size"],
  ["WC2 call on another receiver", "#{BOX}class User\n  def go(b) = b.size = \"s\"\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"],
  ["WC3 multiple write", "#{BOX}class User\n  def go(b)\n    b.size, x = \"s\", 1\n    x\n  end\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"],
  ["WC4 operator write", "#{BOX}class User\n  def go(b) = b.size += 1.5\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"],
  ["WC5 send by a string", "#{BOX}class User\n  def go(b) = b.send(\"size=\", \"s\")\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"],
  ["WC6 send by a computed name", "#{BOX}class User\n  def go(b) = b.public_send([\"si\", \"ze=\"].join, \"s\")\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"],
  ["WC7 method object", "#{BOX}class User\n  def go(b) = b.method([\"si\", \"ze=\"].join.to_sym).call(\"s\")\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"],
  ["WC8 string eval", "#{BOX}class User\n  def go(b) = b.instance_eval(\"self.size = 's'\")\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"],
  ["WC9 tap block", "#{BOX}class User\n  def go = Box.new.tap { _1.size = \"s\" }\nend\n", "User.new.go.size", "Box#size"],
  ["WC10 subclass writes through self", "#{BOX}class Big < Box\n  def grow = self.size = \"s\"\nend\n", "b = Big.new; b.grow; b.size", "Box#size"],
  ["WC11 safe navigation", "#{BOX}class User\n  def go(b) = b&.size = \"s\"\nend\n", "b = Box.new; User.new.go(b); b.size", "Box#size"]
].freeze
