# H2 named scope precondition in template state

```sh
ruby "$d/scope_body.rb" "$app" "$r/scope_body"
```

- cases.json e5d1272d7cd011c64d2d7a9aef7c7707252d05e2dec8874dc6e92febbecff179
- ledger.json f0160979bc28881a0d916647098127b79860510ebfba077d67776526fcf92c0d

Inspect the archived model sources. The 24 explicit scope calls with
arguments in 12 files have a single lambda expression. Conditional on
the enumerated Active Record contracts, all 24 normal results are
relations. In particular published uses a nonempty keyword hash. The
active method on Leaf comes from enum and receives no credit here.
The Book class-method wrapper, scalar find and active enum dispatch
are separate premises in callback_state.rb.

ScopeBody.normal proves the relation result for approved bodies given
the projected Run semantics. The relation-transforming operation
abstracts where with arguments, order and includes. Assume standard
receiver and query API, normal evaluation without nonlocal exits, no
method replacement, compatible relation receiver and same-owner peer
resolution for positioned. Splat-only where, unknown receiver chains,
a scalar and bare where all fail. Standard nil and false scope results
fall back to the relation. The adapter is restricted to this snapshot,
and cannot establish complete Rails lookup. No product RBS is changed.

## Expanded where arguments

    d=verification/derive/peer6/m7
    o=$(mktemp -d)
    sed '/^def main /,$d' "$d/ScopeBody.lean" >"$o/ScopeBody.lean"
    (cd "$o"; lean -o ScopeBody.olean ScopeBody.lean)
    LEAN_PATH="$o" ruby "$d/where_probe.rb" "$o"
    ruby "$d/scope_body.rb" verification/targets/writebook "$o/wb"

WhereExpansion.query proves the normal result under standard relation
dispatch if any fragment guarantees a positive argument count. With no
such witness a zero-length expansion is possible in the abstraction
(counter). This need not be feasible in the application. The bridge
assumes ordinary argument conversion, no hidden keyword forwarding or
nonlocal exit, and correct Prism classification. Bare where keeps the
chain rule. An empty keyword expansion can vanish, unlike a positional
empty hash. A spread array with a fixed element gives a witness.
The 12 isolated examples give seven relations and five chains.
The archived 24 bodies and controls retain both hashes above.

WhereExpansion.negated uses exact zero widths for empty literal array
spreads and empty keyword splats. This permits where(*[]).not(id:1)
without admitting where(*xs).not(id:1). The probe also checks four
normal chains and rejects three unsupported inputs. A rejected input
is not evidence of an exception. The .not rule assumes a standard
WhereChain receiver and a normal return.
