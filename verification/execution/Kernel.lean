import Bridge
open ReaderBridge RubyEval
#print axioms known
#print axioms correspondence
#print axioms readerSound
#print axioms chosen
#print axioms writeThenRaise
#print axioms shortCircuit
example : checked (bytes "class Box\n  attr_reader :record\n  def run(x) = (record || (@record = x))\nend\n")
  (.either .read (.put .arg)) = some (.short true (.atom (.field key)) (.set key (.atom .argument))) := by rfl
example : (run ⟨10,.object 2⟩ (fun _ _ => some (.boolean false))
  (lower (.either .read (.put .arg)))).1 = .normal (.object 2) := by rfl
#print axioms ReaderBridge.Writer.boundSite
#print axioms ReaderBridge.Writer.result
#print axioms ReaderBridge.Writer.rhsRaised
