# Cross-check on the shared shop

This research overlay uses the whole app source denominator, 81 definitions
and 55 explicit arguments. It must not be used for edits or product types.
Work in a fresh ea8278c2 checkout with Ruby 3.4, both bundles installed,
Lean 4.36 and BUNDLE_WITHOUT=scarp. Apply 1524/3ced8bee, 1522/41a22765
and 1523/e1bd9721,c2f114a7,a1d537e0,d9014c50,b38b43cc in order.
Keep this directory as verification/dispatch/common. The previous report
is from 1526/153748b6, derive/run.sh without callers, at the path on
line one of the disposable fixture's changes.log. Set OLD to report.json.

    d=$PWD/verification/dispatch/common
    m=verification/derive
    r=verification/returns
    mkdir -p tmp
    bash "$m/setup.sh" "$PWD" >tmp/setup.log
    s=$(head -1 tmp/setup.log)
    bash "$m/run.sh" "$s" tmp/three
    bundle exec ruby verification/inference/block_domains.rb "$s" "$PWD/tmp/three/sig" "$PWD/tmp/two"
    bash "$r/replay_exports.sh" tmp/one
    ruby -rjson -e 'puts JSON.generate(JSON.parse(File.read("tmp/two/proof.json"))["rows"])' >tmp/two/after.json
    bundle exec ruby "$r/merge_slots.rb" tmp/one/after.json tmp/two/after.json tmp/shared.json
    sed -i 's/? type.block.to_s : nil/? type.block.location.source : nil/' "$r/app_slots.rb"
    bundle exec ruby "$r/extend_peer.rb" "$s" tmp/two tmp/one/after.json tmp/shared.json tmp/join2
    joint=tmp/join2/sig/sigfactory
    bundle exec ruby "$d/cross.rb" "$s" tmp/one/positions.jsonl "$OLD" "$joint" tmp/cross.json
    (cd "$s"; ruby bin/rails runner "$d/super.rb"; ruby bin/rails runner "$d/stream.rb"; ruby bin/rails runner "$d/observe.rb")
    bundle exec ruby "$d/construct.rb" "$s" "$joint" tmp/step4
    SUPER_FACTS="$s/parent.json" bundle exec ruby "$d/construct.rb" "$s" "$joint" tmp/nine
    bundle exec ruby "$d/emit.rb" "$s" tmp/step4/sig tmp/stream
    bundle exec ruby -Ilib "$m/compare.rb" "$s" "$joint" tmp/step4/sig tmp/nine/sig tmp/stream/sig >tmp/control.jsonl

The local block change compares actual RBS source instead of object
identity. The raw nine-result control has two extra diagnostics because
the parent declarations still return void. Apply 1524/b9abeb86 on top
of 3ced8bee before these commands.

    bash "$m/run.sh" "$s" tmp/public
    BODY=1 bash "$m/run.sh" "$s" tmp/direct
    bundle exec ruby "$d/align.rb" "$s" tmp/one/positions.jsonl tmp/nine/exits.json tmp/stream/proof.json tmp/public/sig tmp/direct/sig tmp/check10.json
    bundle exec ruby -Ilib "$m/compare.rb" "$s" tmp/public/sig tmp/direct/sig >tmp/repro.jsonl

Use no INPUTS or separately route the two integer registration rule kinds.
The third rule family rails.string.cast.upcase from the newer producer
is not an integer registration. Preserve that evidence separately.
The released public view must never be inferred from the direct body view.
The latter assumes the upstream input profiles and the two additional
parent contracts. Direct calls bypass normal privacy for the observation.
The event loop case assumes the locked framework behavior, standard connection
and executor, and no interfering changes. It observes a local fake subscriber
and never uses an external transport. Neither replay nor matching signatures
proves coverage, runtime stability or validity of the chosen input domains.
