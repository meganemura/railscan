# Normal exits of guarded validations

From the repository root, use Ruby 3.4, RBS 4.3 and Lean 4.36.

```sh
d=verification/derive/peer6/m7
ruby "$d/guard_exit.rb" verification/targets/lobsters tmp/r74/w/assembled.rbs tmp/r91/validation
sha256sum tmp/r91/validation/proof.json
```

With the frozen 28806530 assembled input expect
7c8e5455e80282257b9f728970c3478cb27e029595a315934339da78a3fbe0a9.
The first 14 rows carry source identity and slot. The last 42 are
negative tests, dropping either result or flipping declaration presence.
The checker verifies inclusion and emission policy. Source identity,
visibility, lowering and decoding are outside the theorem.

GuardExit.sound quantifies over arbitrary state and guard evaluation.
An omitted else and a bare early return produce nil. On a taken arm,
require normal errors.add dispatch to ActiveModel::Errors with the
public normal result contract, including after prior effects. No
claim about exceptions, nonlocal transfers, exact reachability, or
result stability under arbitrary overrides. Withdraw on changes to
the body, dispatch or API. The bare return rule permits any final state.

The syntax filter without early returns found 9 exits. Admitting only
bare returns adds 579, 874, 875, 902 and 1109. Thirteen result unions
were re-read. Slot 786 is a separate conditional model result only.
The protected syntax fails parsing, public would expose a new operation,
and private would exclude some peer calls. No concrete RBS count change.
Historical 977 remains withdrawn.

## Independent binding checks

After the command above run

```sh
ruby "$d/guard_binding.rb" verification/targets/lobsters tmp/r74/w/assembled.rbs tmp/r91/validation/proof.json tmp/r91/links
```

Expected bindings.json a3c24e9a54ec94c590bd3239e7b549c6df2e5c56e2653ac2a55210187a382651
and ids.json 9d54e95e7c23b9a0722efeb7e3e80097a7e757c5f94a02965cbde89bf816af30.

Ripper re-parses each selected definition slice. A separate scanner
reads owner headers and method lines in this flat RBS layout.
GuardBinding.valid links the normal result theorem, matching identity,
literal signature rendering and the protected omission policy.
GuardBinding.covered requires a witness for every selected id in order.
84 row changes and 29 inventory changes failed. These tests include
omissions, extra suffixes and a reversed batch. They provide no evidence
of coverage beyond the 14 independently enumerated slots.

The pinned inventory supplies spans, ownership and ids. Ripper checks
the shape of each isolated body but parsing in isolation can change local
scope. Visibility uses the preceding standalone visibility marker on
these files only. Scanner, hashes, extractor, loaded method identity,
interpretation of RBS text and Ruby simulation remain assumptions.
