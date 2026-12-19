# Independent formal recovery for generated helper calls

After request_merge.md run with the same archived host dependencies:

```sh
r=tmp/r91/reqall2
LEAN_PATH="$r:tmp/r91/host1:tmp/r91/viewproof1" lean --run "$d/ReadFormals.lean" "$r/request/joined.json" tmp/r91/scope_read1/scope.json "$r/chain.json"
```

On the 483 nonbaseline view rows with a checked return profile, read
439 input lists from canonical signatures. 367 have no untyped keyword
rest. Another 72 admit no additional keywords through that rest here.
44 input lists containing untyped positionals stay unsupported. Count
the other 1018 declarations outside this profile separately. The
optional block is opaque. No new authored slots.

Erase the producer's formal list and required keys in effect.
ReadFormals.independent proves arbitrary replacements cannot affect
the checker. Required and supplied slots are checked again against the
parsed declaration. All 88 site signatures parse. 85 pass with hosts
and three lack hosts. Reject 390 controls covering missing required
arguments, foreign values, duplicates and extra positional arguments.
ReadFormals.exactReturn uses the exact selected row and method id for
the decoded return bound, host coverage and origin evidence. Apply it
to the rebuilt call. No uniqueness inference from method spelling.

Accept only the canonical input fragment shown in the source.
The key and value lists assume faithful positional numbering, keyword
expansion and actual argument coverage. Source extraction, mapping of
canonical signatures to raw declarations, live host evidence, validity
of API contracts and the projected body semantics remain premises.
No claim of normal completion or verification of arbitrary Ruby blocks.
