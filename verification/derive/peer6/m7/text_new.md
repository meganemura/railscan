# String input and non-returning callers

After renderer_build.md use the same variables and fresh destinations.

```sh
sed '/^def main /,$d' "$d/PlainNew.lean" > "$r/set/PlainNewCore.lean"
(cd "$r/set" && lean -o PlainNewCore.olean PlainNewCore.lean)
ruby "$d/text_new.rb" "$app" "$r/renderers" "$r/set" "$r/text"
ruby "$d/effective.rb" "$r/text" "$r/text/effective"
```

- rows.json 9e84ddb8356099f009becef0841d1eaec60e583a611d655654e9edb6fc9465c4
- partition.json cb96aa3a78baef2d92ab06a3e24addc02011f62031e39c46550bffa8173f366d

Specialize the single string entry to ActionText::Content and
RQRCode::QRCode. Assume the public String result of to_plain_text.
The baseline builder failed to resolve Forwardable. Load that standard
library for the constructor pass. The separate effective replay covers
the authored inventory only. Seven calls, 118 → 125/140. 21 mutations
rejected. 613/616 unchanged. No new authored type claims.

TextNew.argument checks membership against concrete String or the
standard string alias. Require the usual inclusion of String in that
alias, actual source contract, reader stability and literal semantics.
TextNew.outcome reuses PlainNew for ordinary allocation and models the
outer raise separately. Two exception constructors do not produce
normal method returns. Assume no intervening rescue or nonlocal exit.
No evidence for successful parsing, QR generation, authorization or
arbitrary inputs. Withdraw on changed local flow, reader, signed
history, lookup, external API or RBS decoding.
