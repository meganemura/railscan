# Restricted association attribute records

After reader_state.md run

```sh
d=verification/derive/peer6/m7
r=tmp/r91
ruby "$d/constructor_input.rb" "$r/wbfacts.json" "$r/returns/contracts.json" "$r/set" "$r/inputs"
```

Expected inputs/evidence.json SHA256
d8203a3a4cf50a144ecc246f66852d3cead48eb65af4ba6a9dbb81abf63c5cc0.

The first intersection of schema write types and effective public
writer inputs found 78 keys across nine target classes, repeated
915 times. It admitted arbitrary discriminator strings and foreign
keys. A leafable_type change could violate the closed role set.
The restricted projection drops primary keys, belongs_to foreign
keys and conventional discriminators, type and automatic timestamps.
Nullable writer inputs may receive their non-nil constituent.
39 target-key pairs remain, repeated 498 times. All 105 ordinary
constructors now have a conditional record input instead of an
optional untyped argument. The delegated pair is excluded.
The 613 authored declarations and 616 branches stay unchanged.
No new authored slots or measured call sites. An example in the
Edit target is an optional action field constrained by its enum.

ConstructorInput.project checks the decoded record against both
premise lists and the exclusion list. preserve propagates a state
invariant through any sequence of those writes if each selected
writer preserves it. frame requires explicit independence of the
protected observation. A setter for a different name may still
update a foreign key. These are implications, not writer proofs.
420 altered packets refused. The Ruby replay rechecks method origins,
block parameters, normal result and optional record shapes.

Require exact input support externally. A positional symbol-keyed
hash, only listed keys, suitable values, no dynamic coercion or
nested mass assignment, regular dispatch, no extra writes except
separately justified framework initialization. Open structural RBS
records alone do not enforce closed keys. Schema, reflection,
attribute codecs, writer contracts, extraction, protected-set
completeness and post-allocation callback effects remain premises.
If any is lost retract this profile to the set tree. This is neither
a general replacement of the API nor a permitted-parameters policy.

## Call-side support

```sh
sed '/^def main /,$d' "$d/ConstructorInput.lean" > "$r/set/ConstructorInputCore.lean"
(cd "$r/set" && LEAN_PATH="$PWD" lean -o ConstructorInputCore.olean ConstructorInputCore.lean)
ruby "$d/closed_input.rb" "$r/inputs/evidence.json" "$r/set" "$r/support"
```

Expected support/packets.json SHA256
ddf90ba5a67586ea5b2128304db685e295dec68870b3045c8f399dcd6e2ada51.
ClosedInput.values transfers coverage to a concrete list of writes if
each actual value has a packet witness at its key and union introduction
holds. ClosedInput.excludes rules out protected keys. Together these
supply the input predicate of ConstructorInput.preserve. The RBS parser
checks the simple atomic union grammar separately. Synthetic inputs
include all single alternatives, empty and full records (1089 accepted)
and duplicate, extra, nil and protected keys (927 refused). No evidence
that a real call has this coverage is inferred from these probes.

## Source inventory

```sh
ruby "$d/constructor_calls.rb" "$app" "$r/wbfacts.json" "$r/returns/contracts.json" "$r/calls" "$r/inputs/evidence.json" "$r/set"
```

The app variable is verification/targets/writebook. Expected tests.json
SHA256 eea7043bc1da66d638e1f741ac87272aa07269c29e2aefb8671b83e5f01257f0.
202 files and 96 compiled templates. All three matching singular
method names have competing local definitions. No actual association
constructor dispatch inferred. Seven dynamic sends unresolved.
A separate comparison reuses the target attribute whitelist alone
for literal class receivers with the same spelling, not the wrapper
dispatch or result. Of 23 new/create/create! shapes, 15 fit the input
profile (four app, eleven test). Four password writers, three expression
arguments and one local value need separate evidence. This measures
syntactic compatibility only. Unknown arguments use a refusal marker.
