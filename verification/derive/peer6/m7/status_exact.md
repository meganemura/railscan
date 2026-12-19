# Normal status through nested transaction handlers

After external_names.md use the pinned macro1, tx8 and reqall2 inputs
and a fresh destination:

```sh
d=verification/derive/peer6/m7
bash "$d/replay_status_exact.sh" tmp/r91/statusfull1
```

status.json cfafdf817ae011e6d77b28909bfbecb2d5533c216667bab651eb18f58f4a892f
graph.json 78533e3d94e33bb2555611f556c04a2c37d09ae85d38b689a06960fcd816872a

The WB snapshot already includes nil in save/update results. Re-read
142 generated definitions with the complete external inputs. 222 arms
include 104 bool?, 100 true?, 18 bool. 120 recipes come from the macro
run and 22 from toggle. Compare effective provider and result for each
overload. The model does not establish applicability of the arguments.

StatusMachine handles a separate local in each scope. Absorbing a
rollback after false assignment preserves false. Propagation to a
caller before the outer assignment can leave nil. Other exceptions
escape. The state is arbitrary, with no persistence guarantee.
StatusExact and StatusMachine show inclusion in both directions for
the free model only. Concrete callback reachability is unproved.

Reproduce ten previous target hints independently via eight self
hosts including concerns, and two Page formal inputs. Compare exact
source offsets and call targets. The order of targets in the old
fixture remains a regression oracle. Cross-check the input receiver
types, absence of selected direct overrides, effective results and
exact method keys. Reject a different target giving the same status.
Include both arms of Leaf::Editable#edit. StatusClosure.sound covers
finite returns even on a cyclic graph. One lost Leaf#update! disables
the two private callers and edit. Removing either private caller
alone makes keeping edit invalid. This is proof coverage, no newly
typed slot or product result.

Requires correct AST and body binding, class and concern membership,
stable effective dispatch including generated methods and callbacks,
ordinary transaction and enum semantics, all branch and exceptional
edges represented, and the argument domains used at entry. Closed
world and omitted exits are assumptions. Hash pins and agreement with
a second extraction do not prove the source-to-model map. Changes
to these inputs require regeneration. No refactoring authorization.

## Retention and finite paths

StatusPrune iterates removal of unsupported declarations. total
bounds the number of rounds by initial length plus one. greatest
shows the result contains every dependency-closed alternative inside
the allowed set. These results concern the modeled graph and assume
the complete set of required edges. They hold with cycles.

A nonempty closed set can be a bare cycle. noCycleExit rejects a
two-node cycle without a source for any witness depth. hasReturn
and finitePath connect witness search with finite traces on the
unique closed graph. A witness is existential in the free model,
not evidence of concrete runtime reachability. Among all 2048 WB
retention masks, 768 require further removals. Every retained node
in these trials had a model witness. No gains in the slot metric.

## Additional host evidence gate

hosts.json 5a1f2b7a6d69e1a28ab1ead300d6e9bf2eb510f8ccd70c57c55a5f25f582e078

Expand shared interfaces to recorded model hosts. Look for direct
app overrides of selected instance dependencies and require each
effective public method to have the expected return vector. 157
host-method rows include 15 with absent paths. Attachment, Blob
and VariantRecord have model rows but lack namespace rows in these
facts. The synthetic scope is deliberately limited to recorded app
namespaces and selected method names. The extra gate therefore
withholds their five methods each (27 arms). 127/142 definitions
and 195/222 arms retain this additional evidence. This filter
affects certificates only. No rewriting of the validator inputs.
All eleven caller proofs remain closed after removing these rows.

StatusHosts.eachHost requires host presence, no reported conflict,
and identical results per listed host. It assumes the Ruby list
contains all necessary hosts and that namespace and method extraction
did not miss dynamic dispatch, singleton methods, private framework
hooks or later overrides. The conflict check covers instance calls
only. A positive result does not prove Rails runtime conformance.

## Source-only ActiveStorage probe

```sh
r=tmp/r91
mkdir -p "$r/aspaths1/blob"
for k in record variant_record attachment blob blob/{analyzable,identifiable,representable,servable}; do
  curl -fsSL "https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activestorage/app/models/active_storage/$k.rb" -o "$r/aspaths1/$k.rb"
done
ruby "$d/storage_paths.rb" "$r"/{aspaths1,statusfull1/hosts.json,storage1.json}
```

Eight pinned sources yield ten two-entry paths and five six-entry
paths up to the ActiveRecord boundary. Direct method scans find no
selected conflict. Top-level calls are outside the model. All four
classes invoke ActiveSupport.run_load_hooks. A hook can install an
override after the class body. Activate zero rows pending a separate
dispatch premise or evidence of boot-time resolution.
