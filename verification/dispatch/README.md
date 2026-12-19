# Reachable ordinary sends

This experiment never emits signatures. Run from the repository root with
Ruby 3.4.8, Prism 2.1 and Lean 4.36. Use the checksum-verified shop cache.

```sh
lean verification/dispatch/Prefix.lean
ruby verification/dispatch/check.rb
ruby verification/dispatch/exhaust.rb
ruby verification/dispatch/origins.rb
bundle exec ruby verification/dependencies/cache_shop.rb tmp/cache
ruby verification/dispatch/origins.rb tmp/cache/*.gem
```

The census counts Prism CallNode occurrences in successfully parsed files.
It excludes other forms such as super and implicit VM sends. A direct child
of defined? remains a name dependency. MRI's pm_compile_defined_expr0
can evaluate its receiver and invoke a hook. Never drop the whole subtree.
Literal origins refer to VM classes assuming normal source compilation,
not to the values currently bound to constants. There is no runtime seal.

The finite model is a separate input. Give every possible entry and every
successor between entry and dispatch, including exceptional transfers,
callbacks and interference. Split nodes by possible receiver identity and
lookup context. Use a missing successor node for unbounded interference.
A send node has a chain for one selector, starting at the effective lookup
cursor. Use :absent only for verified misses, a natural number for a
callable semantic definition, anything else for a barrier. Distinguish
epochs, captured environments, alias/super cursors and lexical refinements
in identities. Unresolved visibility, undef, missing hooks, refinements or
super cursors are barriers. Unknown singleton heads must precede the class.
Changes to edges before a hit include insertions via prepended modules.
A suffix is irrelevant only to this first hit. A super inside the hit
requires its own check. A reload can leave old instances alive.

For a fixed graph the Ruby worklist checks equality with the witness IDs.
A second enumerator checks all 3072 two-state inputs in its alphabet.
Lean proves containment given root and successor closure and lookup on
each marked node. It neither verifies the Ruby implementation nor proves
that a graph covers the application. Even exact graph equality can be a
strict overapproximation of actual sends. No proof of reachability of
each alternative or of its return type follows from containment.

Sources consulted in MRI v3_4_8
- [search_method0](https://github.com/ruby/ruby/blob/v3_4_8/vm_method.c#L1322)
- [pm_compile_defined_expr0](https://github.com/ruby/ruby/blob/v3_4_8/prism_compile.c#L4320)

For the optional joint experiment take the added files from pd 1522 comments
e1784589-7a2b-4fe3-be59-bcc2758fa148 (result_graph.rb, blob 1e879493)
and 7945fba2-5779-444c-ae13-0819701b956b (dispatch_graph.rb, blob 43d6d3bb)
into tmp/ side by side. Run ruby verification/dispatch/pair.rb tmp/dispatch_graph.rb.
Reject many-to-one projections before converting identities into keys.
The example assumes a total correct key mapping. Even an injective mapping
within a snapshot cannot establish identity across reloads.

[YJIT tracks callable method entries and singleton assumptions separately](https://github.com/ruby/ruby/blob/v3_4_8/yjit/src/invariants.rs#L134).
It can deoptimize at runtime. An offline rename cannot use a future
invalidation callback to retract a change that already went out.

Run ruby verification/dispatch/values_test.rb for the second receiver pass.
It joins both normal arms, propagates assignment values without reading
a local back, and filters operands of && and || by Ruby truthiness.
No result says an arm is reachable. Unknown local reads remain open even
after a literal assignment because Binding can mutate a local.

Run ruby verification/dispatch/window_test.rb for changes during argument
evaluation. The final histogram partitions origin candidates by syntax
between evaluating the receiver and sending the message. Empty and simple
are local exclusions of explicit calls and coercions only. They do not
rule out concurrent mutation, tracing, GC finalizers, reloads or changes
during evaluation of the receiver itself. Blocks are conservatively open.

Run ruby verification/dispatch/impact_test.rb to compare dependency
invalidation to full replay. Cursor identities are immutable occurrences,
so two appearances of one module share a slot but not an incoming edge.
Insertion or deletion writes the old incoming edge. A cursor changing
owner counts as replacement. Rebinding a constant that feeds a receiver
requires invalidating the old entry dependency even if the new class has
the same name. A newly discovered root invalidates the domain, not just
the records already known. A transition with unknown writes invalidates
all records. This experiment does not lower Ruby effects to writes.
