# Bottom rest and empty argument lists

After route_views.md, using RBS 4.3.0, Ruby 3.4.8 and Steep 2.1.0:

    d=verification/derive/peer6/m7
    r=tmp/r91
    for i in 1 2; do
      opt=()
      if [[ $i == 2 ]]; then opt=(kw); fi
      ruby "$d/arity.rb" "$r/routev2" "$r/arity$i" "${opt[@]}"
      bash "$d/route_validate.sh" "$r/envelope1" "$r/arity$i"
      ruby "$d/arity_read.rb" "$r/envelope1/libs" "$r/routev2" "$r/arity$i" "${opt[@]}"
      lean --run "$d/Arity.lean" "$r/arity$i"/{delta,arity_read}.json "${opt[@]}"
    done
    bash "$d/arity_steep.sh" "$r/steeparity1"
    ruby "$d/arity_consumer.rb" "$r"/{routev2,arity1,consumer4,arity2}
    ruby "$d/arity_mri.rb" "$r/consumer4/findings.json"

SHA256 of arity_read.json for the two outputs and findings.json

    ce114db4083be6b6c4c3b628b8d4a9b00372a2903ac8835e44cfb131becb4907
    4ca7578217491b65a030f8e660be866b3dd6c987ebaeded1313f4dddccd45cc0
    9cfe4b9f05b6279756428450722e6521cb7c4ff55a14028a70a272fbba1f30a4

Both projections change 219 direct declarations, covering 9 authored
forwarders. Recheck 613 authored signatures and 617 branches. A first
attempt to count effective changes using just direct declarations missed
four inherited controller helpers and the Leaf instance entry from
_Record. Among 36,306 effective instance/interface entries on 60 owners,
224 change. Verify their provider, access, method name and exact arms.
No claim about owners outside this inventory. Keep 18 empty rest slots
on the original denominator without extra credit.

Arity.equivalent and kwEquivalent require a bottom with no inhabitants,
arguments after expansion and ordinary frame binding. The optional block
is unchanged. Thus a normal-result theorem transfers on those frames.
This proves neither Ruby dispatch nor equivalent checker diagnostics.
An unknown compatible with bottom invalidates the static analogy.

### Isolated consumer check

Use each of the nine actual method signatures on a separate synthetic
class with two nominal dependencies stubbed. Replay 14 forms per signature
against a zero-arity forwarding control. 90 cells would raise ArgumentError,
36 would return normally. Count error locations, with warnings separate.

| Shape | Missed errors | Errors on normal calls | Warnings |
| --- | ---: | ---: | ---: |
| (*bot, **bot) | 36 | 0 | 0 |
| () | 27 | 0 | 9 |
| (**bot) | 18 | 0 | 0 |
| (*bot) isolated only | 18 | 9 | 9 |

The empty signature loses diagnostics on nonempty keyword splats.
Keyword rest alone retains those on concrete values, but unknown keyword
values still escape. Positional rest alone also rejects empty keyword
splats. Results concern these examples only. Do not apply to product
output, promote an empty domain to a concrete type, or infer rename safety.
Keep the original signatures pending independent checker evaluation.

### Second consumer

    ruby "$d/arity_scarp.rb" tmp/r91/consumer4
    ruby "$d/arity_mri.rb" tmp/r91/consumer4/scarp_read.json

Scarp 0.1.0 x86_64-linux-gnu produced the same diagnostic line and
severity multisets as Steep on all four projections. Check that case.rb
is typed without unchecked regions and there are no diagnostics in
other files. This comparison does not require identical diagnostic text
or prove call resolution. scarp_read.json SHA256
10580aa0c73ca7f91277041e5842cd5821be2c9575b639142b14c2bd7baf6579.
