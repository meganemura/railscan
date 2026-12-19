# Counter result by keyword shape

Follow columns.md then run at the root:

    d=verification/derive/peer6/m7
    r=tmp/r91
    curl -fsSL https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activerecord/lib/active_record/locking/optimistic.rb -o "$r/optimistic.rb"
    ruby "$d/counter_projection.rb" "$r"/{wbfacts.json,ssource1,records2/domain.json,cols1,counts3,optimistic.rb}
    ruby "$d/counter_read.rb" "$r"/{envelope1/libs,counts3}
    bash "$d/column_validate.sh" "$r"/{envelope1,counts3}
    lean --run "$d/Counters.lean" "$r/counts3/checked.json"

checked.json d23afd4445563b51ed8c45d726cbc046254c07a0033903ecefb298e3807bdae9

For Symbol or String and an optional Integer, no block and no keywords,
add a first overload returning self. Keep the original untyped fallback.
44 declarations, 40 effective model methods, 54 host incidences.
The 3 Rails body digests match the archive. The optimistic locking
module has a fourth declaration so the first attempt to classify every
remaining method as model or interface failed. Leave that declaration
alone. Its tap preserves the result under standard dispatch even if
state changes. That source file is pinned separately, with no boot
attestation for the inner path. Assume normal forwarding, no alternate
super target, and preservation of falsey touch through negation.
Truthy touch can skip the inner increment in the abstract model.
No guarantee of callback values, write success or overload selection.
The proof is conditional on the execution bridge. 81 affected pairs
under 40 separate binding cuts. Revoke all on missing lock evidence.
No change to 613 authored signatures or product output.
