# Generated bodies and forwarded blocks

After block_frame.md and block_result.md, use the same Rails tree
(439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7), including actionpack,
activerecord, activesupport and railties under edSrc. The rails
directory additionally supplies the Action Text engine.

```sh
r=tmp/r91
d=verification/derive/peer6/m7
for mod in BlockFrame ForwardFrame; do
  sed '/^def main /,$d' "$d/$mod.lean" > "$r/bind/${mod}Core.lean"
  (cd "$r/bind" && LEAN_PATH="$PWD" lean -o "${mod}Core.olean" "${mod}Core.lean")
done
ruby "$d/forward_frame.rb" verification/targets/writebook "$r/frames/audit.json" "$r/rails" "$r/edSrc" "$r/bind" "$r/ff" "$r/wbfacts.json"
ruby "$d/frame_contract.rb" "$r/results" "$r/ff/edges.json" "$r/bind" "$r/fc"
```

Expected SHA256

```
b2e66bafe1dd90fb2dad4ffdd425725781b9ced1c88d935ee62eb1eb96a2e95b  ff/edges.json
8079c2789a5df3248d581f2eb475ce4fce8b3ddad55ce160516ac686faac6dd8  fc/rows.json
```

The prior 564 of 597 candidate block-independent definitions gain
20. Five engine methods (both table prefix bodies), three positioning
helpers and three markdown methods use expanded or selected bodies.
Five controller helpers and four delegates forward to targets.
The remaining two unmatched editor methods forward a block. Eleven
previously flagged methods are outside this change.

ForwardFrame.transfer transports any predicate of the normal result
and final state across changes of the private caller block. It assumes
complete setup and target transitions with no block observation or
hidden capture. For forwarding this includes preserving the block
through dispatch. 63 damaged edges rejected. A missing possible target
in a nonempty list remains an extraction obligation.

FrameContract.sound specializes the last nine wrappers to normal
returns. Assume zero arguments, genuine dispatch, the supplied target
contract without a block, all possible receiver states covered, and
unchanged return identity through the wrapper. The 11 target edges
include three searchable implementations. The persisted and unsaved
title interfaces join to nullable String. The sample slot zero in
the reader expansion stands for any ordinary integer index. No claim
of a database slot mapping. 45 mutations rejected including removing
nil from delegate types. Signature decoding and visibility of private
controller calls via send are external. The wrapper result is conditional,
not evidence for any additional nonempty argument domain. No changes
to product RBS, rename eligibility, or 903/943.
