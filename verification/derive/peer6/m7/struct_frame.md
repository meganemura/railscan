# Full positional Struct profile

After signed_input.md, use the same variables and fresh destinations.

```sh
ruby "$d/struct_frame.rb" "$app" "$r/templates" "$r/partition/audit.json" "$r/structs"
ruby "$d/effective.rb" "$r/structs" "$r/structs/effective"
```

- frames.json f71ef4539372be072600124c5966fdf56f6ef1a763d65a2e310a95484c78a993
- spans.json 8b4eef101fddf38fe1ad31bbbdc8c47f511f351e5cd978ea9490ad1a2f79877d
- partition.json 81db7b20b755e5eb1bfd22c715ac6c62198d1980c3cf408c1fa28b2e8afd9d7c

Two named layouts previously admitted omitted positional fields and
untyped keywords. For example Response.new.body can return nil despite
the String reader. StructFrame.omitted proves the conflict whenever
the reader rejects nil. Restrict new and [] to full positional inputs
in this research profile. Five named setter arguments and their normal
results now use the corresponding field type. The anonymous block
example has an internal structural profile only. Check all six spans
including the nested new pair with the same start but distinct ends.
Conditional input sites 92 → 98 / 140, 42 outstanding. Nine malformed
frames rejected. Reread 613 authored methods / 616 branches. Generated
setters are outside the authored 903/943 slots.

StructFrame.afterWrites proves reader fit for any field interpretation
given fitting inputs and a sequence of type-preserving writes. Assume
standard Struct layout, argument order, assigned-value setters, ordinary
dispatch and stable referenced values. Exclude arbitrary indexed writes,
allocation bypass, overrides and incompatible alias mutation. Inputs
use the resolved source tuple, JSON closure under array construction,
build result, document fetch with a two-string default and a literal
string array. These source mappings, field-name alignment, dispatch,
RBS decoding and upstream contracts remain premises. Revoke the pair
on layout or input drift. No proof of all constructors or all callers.

## Setup entry and nested user creation

After the previous step run

```sh
ruby "$d/setup_merge.rb" "$app" "$r/structs" "$r/joined/joined.json" "$r/set" "$r/setup"
```

- rows.json 6939382d0cef0939a4762ed29e7b78b45bbf1d247ba5a84b4ca48d2c229959a9
- partition.json d64464612c0a0f28a803ab1ed84fefabe995422d94f33524302cb9f7a5958df1

The shared setup method accepts either controller parameters or
a three-string record. Recheck those two effective branches against
the nested User.new overloads. SetupMerge.mergeOK reuses PermitInput
under the string form and key filtering premises. SetupMerge.literal
uses membership in the full record, with no Rails filtering operation
required for Ruby hashes. The common relation represents field
selection and overwrite only. It does not infer an actual permit
operation from a hash. The role is inserted after filtering.
Assume unchanged permitted status for controller merges, ordinary
symbol keys for literals, stable assignments and the virtual writer
contract. The User result text is checked only. An empty password is
a fitting string that can still fail validation. No proof of successful
save, commit, tap result or callback execution. Three negative records
refused. Conditional input sites 98 → 101/140, no new authored slots.

## Normal result of the shared entry

```sh
cp "$d/TokenReturn.lean" "$r/set/"
sed '/^def main /,$d' "$d/SetupMerge.lean" > "$r/set/SetupMergeCore.lean"
(cd "$r/set" && lean -o TokenReturn.olean TokenReturn.lean && LEAN_PATH=. lean -o SetupMergeCore.olean SetupMergeCore.lean)
LEAN_PATH="$r/set" lean "$d/SetupReturn.lean"
```

SetupReturn.both links the two input derivations to the decoded User
result and final membership. Require normal User construction from
supported fields, a stable local and ordinary transaction and tap
dispatch. Both the transaction and manual creation must preserve
membership of that object. The block may return any value. Reuse
TokenReturn.Tap and abstract the transaction as an effect including
callbacks. SetupReturn.lost refutes a generalized state-sensitive
invariant without final preservation. This is an abstract relation,
not evidence that a Ruby object changes its class. No claim of
persistence, validation success or source-to-model equivalence.
