# Parametric result under an inaccessible argument frame

Follow role_replay.md, then run

```sh
d=verification/derive/peer6/m7
ruby "$d/json_frame.rb" verification/targets/writebook tmp/r91/roles/final tmp/r91/poly
```

The new certificate.json SHA256 is
350d3e7e6327a9a9421c21df30779a16d5c599338c299d148b89ec5640fdc06e.
Effective reread checked 613 definitions, 616 branches and 14 record
origins. One alternative signature at row 645 binds an arbitrary rest
element A in place of untyped. No observed argument class constraint
follows. Keep the concrete ledger at 903/943 and the alternative separate.

JsonFrame.anyArgs discharges both simulation and empty-frame result
premises of RestFrame.polymorphic in a two-phase model. It assumes a
Symbol code and nullable String description on entry, standard Symbol
conversion without interference, ordinary compact, positional rest
binding and no frame reflection. A false description survives compact
and refutes the result without this invariant. Reader declarations are
cross-checks only. They cannot establish the heap invariant. Revoke if
writers, allocation, dispatch, source shape or serialization change.
Neither Ruby lowering nor consumer support for an input-only variable
is proved. No claim about keyword forwarding or block types.

## From factory invocation to the serialized record

Use the same input root with factory/ledger.json (ee369ca7) and
rev4/{SourceExits,Body,Terminal}.lean. The replay compiles the pinned
sources from scratch and takes only the IsText definition from Correlated.

```sh
ruby "$d/json_life.rb" verification/targets/writebook tmp/r91 tmp/r91/poly tmp/r91/life
```

calls.json SHA256 7ad02dbfe5cade333ce08f69ebb9690864eb4af72c960d6af64fdae869bbdef9.
The 112 app Ruby files contain 46 explicit sends to the 13 factories
(34 text, 10 omitted, 2 sentence). All are checked against the earlier
source ledger and the effective factory declarations. This is not a
closed-world theorem.

JsonInit.result combines Factory.sent, two Body.eval instance writes,
the JsonLife heap lookup invariant and JsonFrame normal evaluation.
For successful modeled factory construction the description key is
present and the error field reflects the code. Parameters require text
or nil. Successful dispatch must instantiate Construction for the
returned object, with distinct stable keys, ordinary binding, pure
Symbol conversion and no writes to either field by super. Arbitrarily
many writes to other keys are allowed, including through aliases.
Writes to these keys require a new proof. JsonLife.lost rejects a
description overwritten with nil. A directly constructed instance can
omit description, so retain the optional global key. No new slot credit.

The constructor body is a hand-linked pair of evaluation fragments.
Source shape and model keys are checked separately. Lowering, oracle
identity, decoding, serialization dispatch and the absence of bypasses
remain outside the theorem. Factory.sent now reduces the disjunction
directly using definitional equality. This avoided a default heartbeat
timeout without changing its statement.

## Conditional preservation under field updates

```sh
ruby "$d/json_update.rb" verification/targets/writebook tmp/r91/life tmp/r91/updates
```

observations.json SHA256
5d87d5734921af9bb97165b5d7cc387db9ad386831e4b4626c1ad0b96d5244d5.
JsonUpdate.update proves an iff for maintaining a field invariant after
one write. serialize covers sequences preserving it at every step.
atRead instead checks the last write before observation. A temporary
bad value cannot justify a claim about an earlier read. checked splits
the two reads at conversion and proves inclusion given a standard
conversion result. An intervening change can invalidate description
while leaving the captured code unchanged. resetCode demonstrates that
a final-heap identity check can accept the wrong result.

The isolated MRI run loads the pinned class only. It substitutes a sample
string at non-default sites, uses eight alias-write sequences, and checks
368 site rows against 104 distinct factory/sequence comparisons. The
three nested policies admitted 52 (original code and present text),
65 (any symbol and present text) and 91 (any symbol and optional text).
These are agreement checks on synthetic inputs. They measure neither
app coverage nor production soundness. A separate timing control uses a
non-Symbol converter outside the theorem. No change to global RBS.

## Independent route-domain probe

```sh
ruby "$d/route_domain.rb" verification/targets/writebook tmp/r91/wbfacts.json tmp/r91/poly tmp/r91/routeProposal
```

The boot helper, route location and another helper give a candidate
Book domain for 220. RouteDomain.admissible composes two normal-result
contracts with intermediate state. Treat other data construction, tag
and block effects as part of the second contract. A slug countermodel
prevents reversing this implication. The source-use scan and peer
contract motivate the proposal only. No coverage, no app RBS emission.
