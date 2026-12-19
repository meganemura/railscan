# Loaded literal bodies

Continue view_literal.md with MRI 3.4.8 and the same LEAN_PATH.

```sh
sed '/^def main/,$d' "$d/ViewLiteral.lean" > "$r/host/ViewLiteralCore.lean"
lean -o "$r/host/ViewLiteralCore.olean" "$r/host/ViewLiteralCore.lean"
ruby "$d/loaded_view.rb" "$r/literal/original.json" "$r/host/loaded.json"
```

loaded.json e133d2d5238596ed2365787fddeed7817dc25277ce1a40df493122691c29e30e

Check four literal or conditional bodies against the source plan.
Replace one body in memory at the same file and line with an integer
instead of text. Its digest on disk and apparent location still agree.
Reject that type change, a truncated arm, a changed alternative and
an extra push. Comparing type alternatives does not certify exact
program equivalence. The test runs in a separate process.

LoadedView.simulation maps a normal run in a tiny abstract instruction
fragment to the projected expression semantics. issued proves inclusion
in the decoded alternative list under successful agreement and read-back.
The projected fragment admits a single literal push or an ivar test
followed by two literal exits. Both flag outcomes are possible.
The MRI decoder, descriptor-to-body binding, actual instruction semantics,
truthiness abstraction and stable dispatch are assumptions.
