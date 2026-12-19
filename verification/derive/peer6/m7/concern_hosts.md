# Conditional concern projections

After writer_replay.sh and hydrator_calls.md including nullable_delegate,
obtain the two gem archives from RubyGems as pinned in the Lobsters lock.

    o=tmp/r91/bypass16
    g=tmp/r91/tokenhost
    mkdir -p "$g"
    (cd "$g"; gem fetch typeid -v 0.2.2; gem fetch uuid7 -v 0.2.0)
    bash verification/derive/peer6/m7/concern_hosts.sh "$o" "$g"

    5bbcc8d8bb02b7b92bbc0462956f4172127ec765c359acc52a87d526d7d54f19  hosts.json
    0c83cf941c5ad817e3533d3de09c4493f003998b38c3309339455f1155f14e3a  open_projection.rbs
    b091d14f26cda9078c500f8011a083bb15f28e91e69a24b1ed4592c12421152e  initialized_projection.rbs
    bba2634f30548e6f58756fed79030eb6a876e250054caca69a6870e6b0234137  persisted_projection.rbs

21 fields across 19 direct concern hosts. Add these to 97 research
members, preserving two scaffolding methods. Three alternative files
describe the same 118 application members. No increment to the 1143
authored slots. The open projection admits nil for all 21 fields.
The initialized projection excludes nil on 19 tokens only after an
enabled callback completes, with stable storage and no later writes.
The persisted projection means selected values matching a DB snapshot
under non-null constraints. It gives 20 strings and one optional username.
Never select it merely from persisted?. All overlays remain conditional.

The script checks pinned source sites and schema strings. It loads the
actual concerns in isolated ActiveRecord classes named after each host
with minimal SQLite tables. It does not load their app bodies. For every
token it checks generation, failed reassignment through the public setter,
nil through the bracket writer, and a stored read. Even a persisted User
can have nil in memory before reload. A missing attribute that raises is
outside normal returns. Ordinary String decoding, token generation,
callback dispatch, macro ownership and storage stability remain premises.

The nonempty regex excludes nil on the tested read. Transferring that
result to the next read requires preserving presence. Two different strings
work. A String followed by nil fails at gsub on both isolated hosts.
The Lean theorems concern modeled reads and type names. Parser correctness,
actual host coverage and the mapping of phase to runtime remain external.

### Dependency replay
The same script now runs ConcernCut.lean and concern_cut.rb. Under the
read relation, every proposed type requires schema and binding evidence.
Loss of the callback with no snapshot weakens token to nullable. Each
lostN.rbs is a delta over the 21 readers plus the username delegate only.
All 21 independent binding removals retain the other 20 readers. Only
loss of User#username also drops ModNote#username. Either username loss
invalidates the common guard. The evidence flags are supplied premises,
not a proof that the application cannot change its bindings.

### Direct writer calls
The same script produces writable.rbs (SHA256
877ca301c817617c49de7ee853c772a83a595f6736a6d3dca76c9cf34f840996).
Its 141 members include two auxiliary members, 97 earlier application
members, 21 readers and 21 conditional writers. RBS parsing checks every
overload and rejects duplicate member keys. These are method types for
normal returns only. No guarantee of success or license to rename.

Assume ordinary generated writer dispatch, unchanged token guard and
Active Model write_from_user returning its argument. Then [A] (A) -> A
holds even if the later reader yields a different type. The Lean sequence
proof permits any cast to a nullable string and requires no intervening
raw writes. With a populated token, no nonempty successful token writer
trace is possible. Clearing it via []= invalidates that premise. The
harness deliberately clears the field before each direct public_send.
It checks generated method ownership and identity for nil, false, an
integer, a string and a TypeID across all 21 bindings. This tests the
API premise in isolation. Assignment syntax would mask a wrong return.
Neither the Ruby extraction nor RBS decoding is proved by this trace.
Revoke dependent writers on any binding, guard, schema or API change.

WriterCut tests the writer subset alone. Each local binding loss leaves
20 signatures, global generated writer loss leaves zero and guard loss
leaves just the two username writers. Reparse all 23 deltas separately.

### Aliased storage
The replay also creates alias.json (SHA256
ab2036670e919a9d353c1aa4b23c84b31f0a9640c16ca1ce8bd7c42ab56676ff).
For each of 19 token hosts, clearing a field via an alias or becomes
clears the original. Loading the same primary key via find does not.
All 57 isolated records recover after an exact string overwrite.

AliasRead.normal covers arbitrary finite successful sequences on a single
field indexed by storage location. Assume a sound initial bound, coverage
of every actual write including side effects, stable storage indices and
correct post-cast non-null facts. Re-resolve locations on rebind or reload.
An unknown single destination may hit any index. Empty candidate sets
admit no execution and must never represent unknown. Only a definite hit
can restore a lost guarantee, including duplicate paths to one location.
The Ruby samples check effects, not the completeness of alias extraction.
This changes flow facts only, not global member counts.
