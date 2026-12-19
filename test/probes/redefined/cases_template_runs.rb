# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A template whose text defines a method, run by a call the rule may not read as its run.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\nrequire \"erb\"\n"
T = "\"<% B.class_eval { def title = 1 } %>\""
CASES = [
  ["TP1 public_send result", "#{S}ERB.new(#{T}).public_send(:result)\n", "B.new.label", "::A#label"],
  ["TP2 method(:result).call", "#{S}ERB.new(#{T}).method(:result).call\n", "B.new.label", "::A#label"],
  ["TP3 then result", "#{S}ERB.new(#{T}).then { _1.result }\n", "B.new.label", "::A#label"],
  ["TP4 template in a constant run later", "#{S}TPL = ERB.new(#{T})\nTPL.result\n", "B.new.label", "::A#label"],
  ["TP5 def_method then call", "#{S}ERB.new(#{T}).def_method(B, \"render_it\")\nB.new.render_it\n", "B.new.label", "::A#label"],
  ["TP6 run prints and defines", "#{S}require \"stringio\"\n$stdout = StringIO.new\nERB.new(#{T}).run\n$stdout = STDOUT\n", "B.new.label", "::A#label"],
  ["TP7 template in a local, result via send", "#{S}t = ERB.new(#{T})\nt.send(:result, binding)\n", "B.new.label", "::A#label"],
  ["TP8 template built in a method, run by caller", "#{S}def tpl = ERB.new(#{T})\ntpl.result\n", "B.new.label", "::A#label"],
  ["TP9 src instance_eval", "#{S}B.instance_eval(ERB.new(#{T}).src)\n", "B.new.label", "::A#label"],
  ["TP10 Array of templates each result", "#{S}[ERB.new(#{T})].each(&:result)\n", "B.new.label", "::A#label"],
]
