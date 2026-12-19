# M3 host lookup and shared requests

Follow provider_steps.md. Use a fresh output directory.

```sh
mkdir "$r/host"
lean -o "$r/host/ProviderProbe.olean" "$d/ProviderProbe.lean"
export LEAN_PATH="$r/host"
ruby "$d/host_evidence.rb" "$r/host/batch.json"
ruby "$d/host_plan.rb" "$r/steps.json" "$r/host/grid.json"
```

- batch.json 8e77c8a7d77632ae6adb05a2a6d8269540d667b8b2e9fcc98caae96b2b12c763
- grid.json 2276a689d01d38d09b5dcd1cc44bf59e013eb5f360dc0cadfefd1a342a77e22f
- grid.json.plan a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1

Ruby compares public lookup and UnboundMethod identity against a
reference captured in the same process. Reusing define_method with
a different closure keeps owner and source location but changes the
result from String to Integer. One synthetic case passes, twelve fail.
Code 1 denotes a match to the reference of this request only. Code 2
must never be selectable as a reference, even if every row has it.

HostEvidence.covered proves membership and public identity for every
listed host. normal transfers an invocation contract assuming stable
lookup and an admitted input and environment encoded in the contract.
A complete host list, truthful identity comparison, reference selection,
provider-to-request binding and state preservation remain premises.
These numeric codes cannot be compared across different requests.

The archived 483 projections require 13504 comparisons, with 1020
distinct host/provider keys across 30 hosts and 34 methods. Archived
evidence supplies zero effective checks. Simulated complete matches
pass 1108 slots. Removing the first key invalidates 14 projections and
28 slots. This is an impact experiment only. No product gain, no change
in conditional counts or authorization to rename.

## Indexed replay

```sh
sed '/^def main/,$d' "$d/HostEvidence.lean" > "$r/host/HostCore.lean"
lean -o "$r/host/HostCore.olean" "$r/host/HostCore.lean"
ruby "$d/host_pool.rb" "$r/host/grid.json.plan" "$r/steps.json" "$r/host/pool.json"
```

- pool.json 4d52da658e654de07af619fdbb9be5662876830e1b409dd950cac8a87a831409

Read requested hosts and method names independently from steps.json.
HostPool.exactHost gives each admitted host an in-bounds record cited
by this request with matching method id, host, visibility and positive
comparison. All 483 simulated requests pass. Replacing the first record
with another positive method on the same host fails all 483. Appending
an invalid reference also fails all 483. This discharges the index
binding within the model. The two name dictionaries, request extraction
and actual comparison results still require independent evidence.
