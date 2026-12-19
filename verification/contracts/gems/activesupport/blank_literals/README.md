# Blank literals

`blank?` and `present?` of `nil`, `false`, and `true`: `name.present? ? name.size : 0`.

## What it writes

- `NilClass#blank?` and `FalseClass#blank?` give `true`, and their `present?` gives `false`.
- `TrueClass#blank?` gives `false`, and its `present?` gives `true`.

These are literal types, not `bool`. Steep and scarp drop nil from a value after `x.present?` or `x.blank?` only when the type of nil's method is the literal. The `bool` of `Object#blank?` and `present?` comes from the core extension contract, which runs first.

The gem ships the six types (see "What the gem ships" in `../../../README.md`). It withholds one in an application where Ruby does not find the method in `blank.rb` of Active Support, as when the application defines it again, with the reason in `sigfactory untyped`.

## What it stands on

- The six bodies in `lib/active_support/core_ext/object/blank.rb`, each one literal, by a marker in each.
- `blank_literals_conformance.rb` runs on the bundle's own Active Support. It notes what each method gives and the file Ruby names for it, and checks that each method is the class's own and takes no argument.
- The contract writes nothing when the conformance did not run, and stops the run when it saw other values than the signatures say.

## Why it is right

The build parses the locked source with Prism. It takes one direct, nullary
instance definition per name at the byte range recorded by the body reader.
The conformance also compares its starting line with Ruby's source location.
The expression grammar admits Boolean literals, parentheses and short-circuit
conjunction and disjunction. Both operands must belong to the grammar.
Even `!true` is outside it because Ruby allows overriding `TrueClass#!`.

Ruby proposes the result from that tree and requires agreement with the
shipped table. The certificate reads back the actual RBS and checks each
closed, single overload against the tree in the source evidence.
`BlankLiterals.lean` defines an evaluation relation with separate rules for
skipping and evaluating the right operand. For every accepted expression,
`exact_type` proves that a result is attainable exactly when it equals the
claimed literal. It assumes no Rails equation. The result concerns evaluation
of the expression after entry, excluding asynchronous exceptions.

To replay the certificate after the shop smoke run, set `run` to its output
directory and run from the repository root with Lean and Bundler on PATH.

```sh
d=verification/contracts/gems/activesupport/blank_literals
proof=$(mktemp -d)
bundle exec ruby -r ./verification/contracts/contracts -r "./$d/blank_literals" \
  -e 'puts Contracts::BlankLiterals.certificate(ARGV.fetch(0)) || abort("no certificate")' \
  "$run/portable/contracts/blank_literals" > "$proof/Checks.lean"
lean -o "$proof/BlankLiterals.olean" "$d/BlankLiterals.lean"
LEAN_PATH="$proof" lean "$proof/Checks.lean"
```

Regenerate the report from the lock to check its provenance. Replay alone
trusts the report. The parser, extraction and RBS decoding, the correspondence
of these rules with Ruby, and the identity of the dispatched definition remain
outside Lean. Existing marker, review and observation gates remain in force.
A changed expression can pass the grammar while losing a required marker.

## What it assumes

- No file of the application defines these methods again. The gem checks this where it ships the types: it asks the booted application where each method is defined.
