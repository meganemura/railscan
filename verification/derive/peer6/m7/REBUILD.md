# Replaying the application extension

Run from the repository root with the research Ruby, RBS 4.3.0, Rack 3.2.9
and Lean toolchain on the path. Choose a new output directory.

```sh
bash verification/derive/peer6/m7/rebuild.sh \
  /tmp/r91fresh/out tmp/r91 tmp/r89/base.tsv \
  verification/targets/writebook tmp/replay-out
```

This command starts at saved inputs. It does not boot an application, fetch a
lock or recreate the earlier ledgers. The local paths are examples. Restore
the following files before running on a fresh machine.

| Input | Contents |
| --- | --- |
| First directory | SourceExits, Body, Terminal, Clean and More Lean sources |
| Second directory | Files listed below from the frozen research snapshot |
| Third argument | Ordered 943-slot baseline with its header |
| Fourth argument | Corresponding application tree, including views and tests |

The snapshot contains these inputs.

- `full.tgz` and `wbfacts.json` come from the full signature archive and facts.
- `attr/five`, `rv/expanded.rbs`, `ov3/pair.rbs`, `join2/all.rbs`, and
  `{sr3,shared,doc}/all.tsv` are previous derivation outputs.
- `tx8` contains Translation.lean, inventory.rb, lower.rb and witness.rb.
- `sql` contains Cleanup.lean and SingleYield.lean.
- `duration.rb` is the duration source from the locked framework revision.
- `order3/evidence_order.rb` supplies the independent replay algorithm.

Use only trusted source files. The runner compiles Lean from source and loads
Ruby modules. Pins detect drift in the declared inputs. They do not establish
that the input list covers every possible caller or that extraction is correct.

## Reading the outputs

Compare `run0/sig` with `run5/sig`. The latter withdraws the stream evidence.
The `live.json` files list one-based ledger lines including the header offset.
The emitted identifiers start at 2. The denominator stays at 943.
Inspect `sat2/premises.json` and `sat2/tests.json` for the local provenance
graph. The graph assumes 530 earlier typed positions and checks the order
and closure of the remaining derivations. Omitted edges remain a trust boundary.

The two effective-declaration reports compare all 613 methods and 616 branches.
The proxy arm additionally updates three forwarding copies without adding
slots. A matching effective declaration does not establish runtime dispatch.
The separate view-interface and form-builder experiments use a different
snapshot and are outside these counts.

The reader and call-chain certificates require the indicated send contracts,
correct entry values, faithful decoding and matching implementation identities.
A normal result in the model is constrained by the theorem. Neither an
unknown exit nor an exception demonstrates a successful return. Do not use
these provisional signatures for rename decisions.
