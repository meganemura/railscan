# When a generated reader can return nil

After columns.md use the final composed signatures.

    d=verification/derive/peer6/m7
    ruby "$d/reader_phase.rb" verification/targets/writebook tmp/r91/{fullcols1/counts,phase1.json}
    lean --run "$d/ReaderPhase.lean" tmp/r91/phase1.json
    ruby "$d/reader_phase_mri.rb"

phase1.json f5b09ff5b7401c4778dfb89f8b0fefbb901436d2042e4b875942f79aa7664cb2

Prism finds nine literal instance macro calls defining 14 readers.
Use the effective provider, including RefreshToken::_Record. A direct
class-only lookup missed raw_token. Reparse each reader and six writers.
Five String writers still need nullable readers because the empty
history is possible. One writer also admits nil. Error description
defaults to nil. The remaining seven initialization expressions must
produce a non-nil value of the listed type on every normal path.

Lean checks 22 representative traces. All seven nullable results fail
when narrowed. The other seven fail on pre-write exposure and removal.
For arbitrary finite traces check is necessary for safe and sufficient
given non-nil payload membership. Nullable readers are closed over any
such writes, removals and observations. A trace ends with an implicit
read. Model an early read as expose, even without a syntactic ivar
reference. False is a present value. The isolated Ruby controls also
show that allocation alone cannot establish a required field.

Assume the same receiver and slot, actual macro dispatch, complete
exposure and mutation traces, stable payload membership through alias
effects and correct decoding of optional types. The finite table
classifies initializer expressions manually and assumes ordinary
construction without escape for required readers. No proof of those
hypotheses from Prism, of all construction paths, or of write payload
membership. Withdraw the required result if an admitted history fails.
No additional authored credit, product changes or rename permissions.

## Ordering, omitted inputs and super

    r=tmp/r91
    o="$r/orderlean"
    mkdir -p "$o"
    sed 's/^def main /def phaseMain /' "$d/ReaderPhase.lean" >"$o/ReaderPhase.lean"
    (cd "$o"; lean -o ReaderPhase.olean ReaderPhase.lean)
    ruby "$d/reader_order.rb" verification/targets/writebook "$r"/{fullcols1/counts,phase1.json,order1.json}
    LEAN_PATH="$o" lean --run "$d/ReaderOrder.lean" "$r/order1.json"
    ruby "$d/reader_order_mri.rb" verification/targets/writebook "$r"/{phase1,order1}.json

order1.json 8fb35e9e746760f76be89b923a3255346526de826f631697b61bcc85b51571ec

Recover eight writes in four straight-line initializers, including the
two omitted arguments. Each constructor has at most one optional input.
Error description can default to nil. EmbedProvider attributes uses
a non-nil fallback followed by intersection. Treat super as a possible
read of every field. It follows both assignments in Error. Reject each
lost write and unknown input. Inserting an observation before each
statement and at exit gives 19 compatible and 13 incompatible field
observations. A Ruby reconstruction with omitted arguments reproduced
both counts in anonymous classes. These are injected observations, not
13 failures in the application.

ReaderOrder.applyPlan transfers the presence check across erasure of
payloads. The writer proofs, ordinary calls including map and intersection,
absence of exposure within right-hand sides, no unmodeled writes including
in super, faithful trace lowering and initialized receiver discipline
remain premises. A class with additional optional inputs needs independent
choices before reuse. No change to the authored denominator.
