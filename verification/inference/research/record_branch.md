# Guard transfer at a local copy

On main 3177a7b8 with Ruby 4 and Shop configured, set P to the
absolute research directory verification/inference. Run
`COPY=1 NORMALIZE=1 bundle exec ruby -Itest "$P/record_branch_live.rb" scarp`
and repeat with steep. Save stdout separately. Run
`ruby "$P/record_branch_compare.rb" scarp.log steep.log` and
`ruby "$P/guard_copy_test.rb"`. Without either flag the finder result
itself is guarded, and both checkers already narrow it. That control
also emits bool for the storage and reader even though Packing.new
has not called pack yet. Always include nil for the cold state here.

An adjacent local copy shares the guard receiver value. In a private
analysis copy, test the copied local instead. Record source, byte
offsets, contract hashes and both dispatch owners. Withdraw on intervening
statements, another owner or stale facts. The derived type of the original
local may be less precise after substitution. Never replace diagnostics
with those of the transformed program. The fixture has no other use of
that local. Assume ordinary locals, standard finders and generated
predicate, complete private callers and field writes, no reflection.
Require new evidence after rewriting. Do not reuse transformed offsets.

| synthetic Shop | returns | argument | field | typed calls | diagnostic lines |
|---|---|---|---|---|---|
| copy | 0/4 | Order? | 0/1 | 8/9 | 15 |
| analysis copy | 4/4 | Order | 1/1 | 9/9 | none |
| narrow signature on original (reject) | 4/4 | Order | 1/1 | 7/9 | 6,11 |
| normal results on original | 4/4 | Order? | 1/1 | 8/9 | 15 |

The generated gift_wrap? returns bool when reached on Order. A nil
receiver would raise before the write; never infer that the call is
safe from the normal return. Retain the input and original diagnosis.
Candidate only, including the normal results. Declaration completeness
0 complete, 1 partial, 3 missing to 4 complete; not body coverage.
Restoration exact. Full replay scarp 40.178s/160632 KiB, Steep
62.500s/484984 KiB. No real app measurement or rename evidence.
