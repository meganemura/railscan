## From a normal result to storage and a block

Run with the same Ruby and checkout as gateway.md. In a shell, set P to
the path of this directory. Use bundle exec ruby -Itest for each step.
Run gateway_storage.rb scarp and gateway_storage.rb steep, saving stdout
separately. Compare both files with gateway_storage_counts.rb. Repeat with
PROJECT_BLOCKS=1. The denominator is fixed by the source: eight returns,
six inputs and one field. A missing declaration or an untyped component
counts as missing. Block inputs and call observations are separate.

For the isolated experiment run map_context_probe.rb, then run again
with OBSERVE=1 and -r"$P/map_observe.rb" before the script path to see the
actual witness, or -r"$P/map_on.rb" to project the block result. Run
map_projection_test.rb for rejected shapes. Changing the previous result
hint did not solve the issue. Both checkers report a concrete block result
even when the outer result retains an unknown type argument.

The projection uses a fresh literal receiver, one ordinary block parameter,
a single normal expression, the core contract and a result variable not
shared with ordinary or yielded inputs. An ambiguous target, additional
overload, replaced method, block transfer, nonuniform element type or a
change of the declarations invalidates the witness. This is a conditional
experiment. Receiver and block call coverage still need independent checks.
