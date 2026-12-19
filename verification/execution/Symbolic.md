## Finite translation checks

Run bash body.sh APP OUT. The input is a tree with app/{models,controllers,jobs,helpers}.
Every method body is counted, including nested definitions. Parameter default
evaluation and method installation are outside this boundary. The audit reopens
the sources, reruns the same Prism translation, and checks the Lean shape.
The second check compiles the IR to a **synthetic** Ruby method, executing
Ruby control flow on MRI with fresh variable names, quoted values and no app
dispatch. It compares outcomes and final instance variables with Lean.
Seeds are nil, false, 0 and [0]; the last also initializes referenced fields.
This is not an independent proof of the front end. The two consumers share
the IR. A dropped child or wrong operator in that IR may fool both.

* B-BLOCK: the fixed iterator shapes require ordinary Array methods, tap,
  then or the stated transaction semantics. Otherwise an explicitly permitted
  synchronous method supplies a finite argument stream at yield:site and
  consumes the answers at done:site. No hidden receiver change, escaping
  closure, intervening effects, rescue of callback exceptions or adaptive
  yields. A symbol proc requires unary yield. Withdraw on overrides, arity
  mismatch, escaping blocks, changed rollback or unexpected effects by
  denying permits. A missing edge is unknown even in a rescue.
* B-EDGE: literals (regexp/float), range, yield, super, forwarded arguments
  and dynamic exception construction require site-specific dispatch evidence
  for this entry, including actual arguments and block context. Only normal
  and exceptional exits are represented at these edges. Revoke the edge on
  context or implementation change. A normal reply to raise is unknown.
* B-TEST: symbolic sends return [seed], except conversion, exception and
  yield operations in Symbolic.lean. These are test inputs only. Ruby
  NoMethodError against Lean unknown is uncovered, never a successful match.
  The tests compare values structurally, not object identity, dispatch traces
  or local-variable liveness. Never carry a fixture world into a product proof.

Probe.lean and compare.rb additionally use direct synthetic source, including
a concrete literal oracle for three specified examples. They are distinct
from the per-body checks and from any model theorem.
