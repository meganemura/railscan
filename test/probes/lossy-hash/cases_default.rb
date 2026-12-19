# [name, source, run-time expression]: the type written for the target must hold the value.
# A hash literal whose default is set later answers a missing key with that default.
CASES = [
  ["D1 default= on a literal", "class Q\n  def get\n    h = { a: 1 }\n    h.default = \"s\"\n    h[:b]\n  end\nend\n", "Q.new.get"],
  ["D2 default_proc= on a literal", "class Q\n  def get\n    h = { a: 1 }\n    h.default_proc = proc { \"s\" }\n    h[:b]\n  end\nend\n", "Q.new.get"],
  ["D4 a read after fetch", "class Q\n  def get\n    h = { a: 1 }\n    h.default = \"s\"\n    h.fetch(:a) + 0\n    h[:zz]\n  end\nend\n", "Q.new.get"],
  ["D6 values_at", "class Q\n  def get\n    h = { a: 1 }\n    h.default = \"s\"\n    h.values_at(:b).first\n  end\nend\n", "Q.new.get"],
]
