## Conditions for moving a rule into the generator

Run ruby product_steps.rb ../../tmp/self222.json > research/product_steps.tsv
from verification/inference against the frozen ledger for boot b54a88c7.
Join premise and slots to wb_slots.tsv. There are 298 evidence records
for 383 slots (376 gains and 7 changes to existing types). Files refer to
Ruby files under lib/sigfactory. Conditions include upstream requirements.
Rule and boot are search hints assigned by vocabulary. They do not establish
sufficiency. Outside_lib lists assumptions that the generator alone cannot
guarantee. Recheck dependencies on any change of input or dispatch.

Prefer a single boot predicate without new closed world, input or framework
assumptions. The five native writer slots require identity on normal return
only. Reads can still be nil. Controller results overlap existing contracts.
Affected rows need synchronous execution and adapter constraints, permit
needs a request domain, and default arguments need a complete call inventory.
The effect on production measurements is unknown.
