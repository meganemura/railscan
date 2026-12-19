# Historical boot and body alignment

After external_names.md and status_exact.md, from the repository root:

```sh
r=tmp/r91
d=verification/derive/peer6/m7
bash "$d/rebuild_inputs.sh" "$r" "$r/envelope1"
bash "$d/fetch_status_sources.sh" "$r/ssource1"
ruby "$d/status_bindings.rb" "$r"/{wbfacts.json,envelope1,ssource1,statusfull1/hosts.json,sbind2.json}
LEAN_PATH="$r/statusfull1" lean --run "$d/StatusBindings.lean" "$r"/{sbind2.json,statusfull1/status.json}
```

manifest.json d74a5a8fe1a7cf8c463484265b079f196f28e4699ee096b9b1885aadc27e5c2c
sbind2.json 9ed35d3ab69eb9072435873d23ee8d5f17ef3081f2a27bec356ed347fc987f32

The frozen input set has 249 entries. The clean WB checkout 45422f2
matches 246. Reconstruct two exact hashes using the format-67 init
template from f8a0890d and full_check switches. Gemfile.lock remains
different (boot 3a41d89a, checkout b8722006). The benchmark gem_app
step adds dependencies to a disposable bundle. We do not infer the
contents of the missing lock. The 51 library names recorded in facts
include minitest, leaving only three nominal additions. All three
RBS validations pass and the 613 effective method rows remain equal.
All results here and in external_names.md are local reconstructions.
Do not attribute these to an identical boot environment.

Only use f8a0890d as an independently pinned format-compatible
comparison. No assertion that it generated the archive. Definitions.typed
can read an ancestor behind an override. Require an empty ahead list
as well as path, gem, definition kind and parameters. load_hooks
alone would give only a name and base. Check 140 typed rows over
20 hosts, including the assign_attributes and toggle dependencies.
Recompute 17 method digests from pinned Rails 439aad5a. All match
active bodies. Dropping any body or adding a shadow to any binding
reduces the eligible set.

106 generated rows, including shared copies, pass the source comparison.
84 also match the historical body lists. All 22 toggle! rows fail
the latter for update_attribute (observed 5450e2d7, listed c316c96a).
Among 15 ActiveStorage candidates this gives 15 and 12 respectively.
Keep these separate from the namespace filter. Do not activate any
of the missing namespace paths. The historical return contracts are
not reused. StatusBindings.normal requires a rollback-aware run and
an indexed matching result independently.

The binding list, receiver expansion, translation into rules, and
the 67 request's answering modules are premises. Neither active body
identity nor an empty ahead list proves that super reaches that body.
In particular implicit_persistence_transaction has no observed method
row here. Assume the standard transaction implementation, no overriding
inner sends, no intervening redefinitions and stable snapshot order.
Withdrawing those assumptions suspends runtime applicability even if
outer evidence stays green. No claims about products or renaming.
