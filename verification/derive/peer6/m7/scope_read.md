# Independently check the host denominator

Continue return_read.md using the same LEAN_PATH and the original
37-view inventory. The 30 indexed hosts retain their ids. Add the
other seven to the inventory before computing helper inclusion.

```sh
sed '/^def main/,$d' "$d/ReturnRead.lean" > "$r/host/ReturnCore.lean"
lean -o "$r/host/ReturnCore.olean" "$r/host/ReturnCore.lean"
ruby "$d/scope_read.rb" "$r/joined/certificate.json" "$r/wbfacts.json" "$r/steps.json" "$r/host/grid.json.plan" "$r/scope_read"
```

- scope.json 480c157ab6a65a830b2c481b6ca7207baedef1bb595b7d68d6be7872a2b20a48
- short.json 2b795c81d7f92e685505d21f3844bc08e1c7f1cbfd62c9a0d33ae643a8cb0a46
- new.json 01e3ad9fa1f4313309d7cd30dbcbda739cf6540042b1f7f76c1c9b7c228d20bb

Removing a host and its index together passes ReturnRead in isolation.
ScopeRead rejects the shortened certificate and also rejects the original
certificate if a previously unrelated host starts including the helper.
The original inventory and full certificate pass. ScopeRead.scope ties
every nonbaseline entry to a demand, matching origin owner and method,
a linked witness for each required host and return inclusion.
The inventory and lexical names still come from trusted extraction.
The observations are reconstructed, not official production evidence.
