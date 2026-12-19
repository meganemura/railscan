# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Code that a template engine or an instruction sequence runs defines a method of any name.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
CASES = [
  ["RN1 ERB result_with_hash", "#{S}require \"erb\"\nERB.new(\"<% B.class_eval { def title = 1 } %>\").result_with_hash({})\n", "B.new.label", "::A#label"],
  ["RN2 ERB def_class", "#{S}require \"erb\"\nK = ERB.new(\"<% B.class_eval { def title = 1 } %>\").def_class\nK.new.result\n", "B.new.label", "::A#label"],
  ["RN3 ERB src evaluated", "#{S}require \"erb\"\neval(ERB.new(\"<% B.class_eval { def title = 1 } %>\").src)\n", "B.new.label", "::A#label"],
  ["RN4 ISeq compile_prism eval", "#{S}RubyVM::InstructionSequence.compile_prism(\"class B; def title = 1; end\").eval\n", "B.new.label", "::A#label"],
  ["RN5 ISeq of a method body to_binary load", "#{S}bin = RubyVM::InstructionSequence.compile(\"class B; def title = 1; end\").to_binary\nRubyVM::InstructionSequence.load_from_binary(bin).eval\n", "B.new.label", "::A#label"],
  ["RN6 Kernel#load of a written file with wrap", "#{S}require \"tmpdir\"\npath = File.join(Dir.mktmpdir, \"z.rb\")\nFile.write(path, \"class ::B; def title = 1; end\")\nload(path, true)\n", "B.new.label", "::A#label"],
  ["RN7 instance_eval of a file's text", "#{S}require \"tmpdir\"\npath = File.join(Dir.mktmpdir, \"z.rb\")\nFile.write(path, \"def title = 1\")\nB.class_eval(File.read(path))\n", "B.new.label", "::A#label"],
  ["RN8 binding.eval of a joined string", "#{S}binding.eval([\"class B;\", \" def title = 1; end\"].join)\n", "B.new.label", "::A#label"],
  ["RN9 TOPLEVEL_BINDING eval", "#{S}TOPLEVEL_BINDING.eval(\"class B; def title = 1; end\")\n", "B.new.label", "::A#label"],
  ["RN10 require of a written file", "#{S}require \"tmpdir\"\npath = File.join(Dir.mktmpdir, \"z.rb\")\nFile.write(path, \"class ::B; def title = 1; end\")\nrequire path\n", "B.new.label", "::A#label"],
]
