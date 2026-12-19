# [name, source, run-time expression]: the type written for the target must hold the value.
# A loader in the app's own code revives an object with variables that no write in the text gives.
RQ = "class Q\n  def initialize = @x = 1\n  def get = @x\nend\n"
CASES = [
  ["V5 YAML.unsafe_load in the app", RQ + "require \"yaml\"\nclass Maker\n  def make = YAML.unsafe_load(\"--- !ruby/object:Q\\nx: s\\n\")\nend\n", "Maker.new.make.get"],
  ["V6 Marshal.load in the app", RQ + "class Maker\n  def make = Marshal.load(\"\\x04\\bo:\\x06Q\\x06:\\a@xI\\\"\\x06s\\x06:\\x06ET\")\nend\n", "Maker.new.make.get"],
  ["V7 Psych.safe_load with the class permitted", RQ + "require \"yaml\"\nclass Maker\n  def make = Psych.safe_load(\"--- !ruby/object:Q\\nx: s\\n\", permitted_classes: [Q])\nend\n", "Maker.new.make.get"],
]
