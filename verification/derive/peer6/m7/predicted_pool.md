# Compare a predicted host set with the separate boot report

After anchored_origins.md and source_cut.md, use the saved WB facts.
No boot is performed. Inputs named ripper1.json and sources1.json are
the two pinned manifests in those instructions.

```sh
r=tmp/r91
d=verification/derive/peer6/m7
base=https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7
curl -fsSL "$base/actionpack/lib/abstract_controller/helpers.rb" -o "$r/abstract_helpers.rb"
ruby "$d/predict_hosts.rb" "$r"/{wbfacts.json,ripper1.json,sources1.json,abstract_helpers.rb,host1/grid.json.plan,predict1.json}
LEAN_PATH="$r/inventory4:$r/reqall2:$r/vbind1:$r/host1:$r/viewproof1" lean --run "$d/PredictedPool.lean" "$r"/{predict1.json,host1/grid.json.plan,reqall2/request/joined.json}
```

Predictions only, sorted and serialized by JSON.generate:

- keys 93432cd4ec9bc34a7c65c2a0a7744d3cd9609bf841ac9a167bf1fcaf6dcfb792
- rows 9dd739b123533140d1bd342ebe4b48b4abeab214f01bece6bf0032951c3b048d

The format 67 model includes 1020 public host-method identities.
The candidate list adds 121 helper_method forwarders and seven
ActionText methods in ApplicationMailer. Use class_eval's caller
line for the forwarders. These predictions assume ordinary setup,
no extra overrides and the exact pinned sources. PredictedPool.selected
finds a corresponding row for each admitted site host. Changing one
required digest keeps all 1148 match labels but breaks coverage.

Separate one-boot research observation reported on 1524 in 63213445:
main fd208876, WB 45422f2, Ruby 3.4.10, facts format 69. 1148 match,
no other statuses. SHA256 prefixes d27a217f34633e3c (runner facts),
a686878c5789b045 (rewritten facts), 4d781ca28bcfc730 (snapshot).
The view context can be built lazily. A later request may differ.
No row-level inference from the observed tally. Never use the generated
prediction as an observation or as product acceptance evidence.
