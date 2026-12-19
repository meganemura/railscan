# Literal translation arguments and forwarding

After scope_read.md use the same LEAN_PATH.

```sh
sed '/^def main/,$d' "$d/ScopeRead.lean" > "$r/host/ScopeCore.lean"
lean -o "$r/host/ScopeCore.olean" "$r/host/ScopeCore.lean"
ruby "$d/template_symbol.rb" "$app" "$r/wbfacts.json" "$r/host/grid.json.plan" "$r/joined/certificate.json" "$r/scope_read/scope.json" "$r/symbols"
```

- symbols/positions.json b594f8b24bb8e2d45552bed8008b095c8783a1c9ea52ff7a80a0208b3a703dff
- symbols/sites.json b19094dccabf9bda644398d0ad76791b8b1f0e44f19d8cf38b7debe80d48faaf

Of 88 candidate calls, the most frequent helper accounts for 26
calls across 13 compiled templates. All 19 literal translation keys
occur. Match their set to both canonical RBS signatures. Require the
exact two-step path. A first checker accepted a single retained step
in isolation. The final route checker rejects 182 inconsistent cases
including truncated and reversed paths, missing or unknown hosts,
an unknown key and a mismatched method id.

TemplateSymbol.both establishes path shape. For each listed step and
host, applies shows key membership, selected method and origin evidence,
and SafeBuffer inclusion in the projected normal model. Assume faithful
template extraction and host enumeration, correct name resolution,
unchanged forwarding through the block, valid API contracts and stable
dictionary contents. A recorded path is not proof of execution or
argument evaluation. The 26 applications add no authored slots.
