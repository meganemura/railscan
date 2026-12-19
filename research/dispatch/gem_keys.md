# Derived signature invalidation v1

Store research candidates only in /mnt/project-files/research/gemderive/<lock sha>/.
Use the resolved runtime graph per lock and platform, never the merged priority graph.
Each unique node ID binds a resolved package including source and platform.
Supply all archive paths and original bytes to tree. Pin archive provenance.
The SHA256 includes sorted paths, byte hashes and ordered body keys and digests.
Reject missing files, untrusted manifests, unsupported bodies or incomplete edges.

Pass keys the resolved graph and runtime fields as in test_keys.rb.
Use full Ruby description, RBS version, core and stdlib tree hashes and immutable
sigfactory build version. Include rule, parser and external axiom revisions in
the build identity. Dependency entries contain the derived RBS byte SHA256 and
child key. Build leaves first. A changed key withdraws that node and every
ancestor even if its output happens to match. Verify stored output hashes before
reuse. A changed output alone invalidates consumers. Missing or cyclic inputs stop
the affected component. Recompute after lock, source or environment changes.

Keep boot evidence separate per application and reload generation. Bind specs
to checked graph versions and expected digests to the trusted archive, never
to the booted file. inspect_run requires both active answers. Preserve raw
findings per process. Recheck after mutations. Owner checks alone cannot rule
out subclass overrides, aliases, refinement or same-location eval. Require
separate receiver lookup and stability evidence or stop. Include these premises
in every proof. Each alternative lists ALL required facts including own
definition. supported recomputes the least closure from scratch. Retract
dependent signatures and repeat upward when the effective RBS changes.

witnessed is a necessary filter only. Use complete parts from successful app
conformance on this same snapshot. Reject unreviewed closure, stale or incomplete
tracing and ambiguous calls separately. Recompute supported with witnessed
methods only for adoption. No candidate is adopted by the synthetic test.

For a module_function call require a separate public singleton dispatch
premise. The private instance definition can stay active when the public copy
is replaced. On MRI run copy_gate on the pinned owner, archive path in the
installed tree and fresh definition states within the same mutation epoch.
Only matching_copy permits that premise. Bind trace events to the singleton
defined_class, receiver and called name too. A file and line witness alone
cannot distinguish calls to the private instance method. Without stable
lookup, complete call evidence and a validated derivation keep it pending.

trace_copy observes one synchronous block. Supply a fresh state reader and
a monotonic integer generation covering all relevant mutations. Without a
reliable generation, pass a reader returning nil and retain no witness.
Require entered together with successful conformance and matching RunEvidence
in that same epoch. An entry need not return normally. Unobserved does not
mean unreachable. The filter excludes other threads and fibers even when
the VM accepts target_thread alongside a method target. Async work needs
its own scoped evidence. The trace identifies the invoked method, not the
syntax of its caller or a particular source call site.

### App specialization (conditional only)

Use a separate graph node per specialized lemma with mandatory `:app`
(see test_app_keys.rb). Never fall back to the general node on missing input.
Recompute the exact lock digest and the independently checked caller-closure
digest before every reuse. Include negative coverage facts (dynamic entries,
template inventory, boot owners and generation) in closure. For every checked
site/context/target tuple supply canonical nonempty strings for those three
fields, the whole argument vector (including keyword/block shape), and the
support digest. Join alternatives for a tuple before hashing. An unchecked or
unknown possible caller prevents setting complete. A digest compares inputs;
it cannot certify their completeness. Do not use the specialized output as
evidence for its own input. Dropping the app field changes the key and requires
a fresh independent derivation. Keep this count separate from general lemmas.
