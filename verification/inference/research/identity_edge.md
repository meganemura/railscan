## Result projection through a storage helper

Use the environment from gateway.md. Set V to the absolute path of the
directory containing gateway_storage.rb. Run this in a disposable directory
for logs, with the test project's Gemfile and test directory available.

    export PROJECT_BLOCKS=1 FORWARD_LOOKUP=1
    for FORWARD in closed open; do
      export FORWARD
      for c in scarp steep; do
        IDENTITY_EDGE=0 bundle exec ruby -Itest "$V/gateway_storage.rb" "$c" > "base-$FORWARD-$c.log"
        IDENTITY_EDGE=1 bundle exec ruby -Itest "$V/gateway_storage.rb" "$c" > "edge-$FORWARD-$c.log"
      done
      bundle exec ruby "$V/identity_compare.rb" "base-$FORWARD-scarp.log" "base-$FORWARD-steep.log" "edge-$FORWARD-scarp.log" "edge-$FORWARD-steep.log"
    done
    for c in scarp steep; do
      FORWARD=closed RELOAD_EDGE=1 IDENTITY_EDGE=1 bundle exec ruby -Itest "$V/gateway_storage.rb" "$c" > "edit-$c.log"
      bundle exec ruby "$V/identity_reload.rb" "edge-closed-$c.log" "edge-open-$c.log" "edit-$c.log"
    done
    bundle exec ruby "$V/identity_edge_test.rb"

With twelve returns, nine inputs and two fields, the exit and map rules
already recover fourteen slots when both callers have typed actuals.
A shared formal joins Error and bool, and storage includes nil. Only the
first caller's normal result narrows from Error or bool to Error. When
the second caller passes external input, eight slots survive before the
projection and nine after. The field and formal stay unknown. This counts
no application gains. The same edit and its inverse preserve cached files
across the edit, refresh boot facts and match both clean runs exactly.

The relation is conditional on the observed owner, original name, current
definition, fixed dispatch and sound actual argument. A dynamic replacement
of a body under the same name can violate it. Discard the evidence on any
source, boot, dispatch or argument change. Do not reuse a cached decision
across a change of research switches. Intermediate records show candidate
rounds and must be replayed against the final signatures.

Run edge_inventory.rb with a source root for syntactic prioritization only.
All definitions under app are counted, including singleton definitions.
An identity name match alone provides no evidence of dispatch or coverage.
