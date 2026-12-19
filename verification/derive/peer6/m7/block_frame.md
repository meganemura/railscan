# Private caller block independence

Start with view_yield.md. rails contains the pinned Action Text sources.
edSrc contains the same Rails revision's Active Support attribute accessors.

```sh
d=verification/derive/peer6/m7
ruby "$d/block_frame.rb" verification/targets/writebook tmp/r91/yields tmp/r91/rails tmp/r91/edSrc tmp/r91/frames
```

Expected audit.json SHA256
43f3b2495835786fb152d3d2714a67ab359d3cc3a3415cc7d3bd61bc638050d1.

Of 597 definitions with unspecified block vectors, a first pass found
523 candidates, then 547 after literal accessors and distinguishing an
exclusive range, then 564 with 12 generated class-variable accessors
and five pinned library methods. Twenty-two unmatched definitions and
eleven sensitive definitions remain. No change to block signatures or
the 943 primary slots. A super mutation invalidates each certificate.

BlockFrame.result transfers any result predicate from an absent caller
block to arbitrary supplied blocks in a machine with a separate block
register. All ordinary operations and finish must be block independent.
The supplied block can only be observed through a sensitive operation.
A counterexample permits implicit super to observe it. This is conditional
noninterference, not a proof of the original result or arity.

Prism and lexical checks are syntactic filters, not a proof that all
sensitive operations are detected. Assume ordinary method resolution,
matched owners and macro expansion, no reflective or native access to
the implicit block, no hidden forwarding and no alternative definitions.
The Rails accessor default block runs at definition time. Invocation
uses generated variable reads and writes. A closed result describes
only calls after ordinary parameter binding. Revoke on extraction,
dispatch, macro or body changes. No app RBS is written.
