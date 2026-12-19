# Resolving residual collection paths

After assoc_many.md run
`bash verification/derive/peer6/m7/many_graph.sh tmp/r91/cert.I76NX9Dw`.

Reconstruct association topology using literal source options and Active
Record 8.1.4.1 with isolated SQLite tables. Extract child and key pairs
in reflection order, then reverse for the outward route. Inverse options
recover from_story_id and to_story_id rather than a guessed story_id.
Story#suggested_tags resolves to Story through source: :story. Guessing
from the reader name would produce an incorrect target.

The selected 26 macros have 12 single-hop paths, 13 two-hop paths and
one three-hop path. Lean verifies each path's integer join columns and
final model against the supplied reflection facts. Removing one of the
82 endpoint occurrences invalidates its path. With the earlier cache
and record premises, 78 additional conditional declarations yield
1040 members plus two auxiliary members. The 65 has_many declarations
supply 260/260 selected operations in this projection. This is a
four-operation inventory, not an application typing percentage.

The proof checks connectivity in the supplied graph, not equivalence
between Rails and the extracted graph. Class identity, actual keys,
scope projection, callback effects, primary-key mapping, cache and
record bounds and generated method ownership remain external. The
fixture strips scopes and non-topological options. It verifies proxy
returns and empty ID and writer calls. It does not guarantee successful
nonempty writes through read-only joins. Revoke the added signatures if
those premises are unavailable. The earlier collections.rbs remains
the less demanding projection.

    dbb22285711542c26147533bc5ef19db094a665cd11a0238f4f3427f93e3b7e9  many_graph.json
    5858cd88e4aa59b0aff0d73acce0c437da9add80776d7b03555d4f2da4006eb6  many_columns.json
    d3f8a9ea6d6b7d8112f23bc8bceda83a80aa565e85a495b8347207d3b0718429  graph.rbs

## Combined withdrawal
After many_deps.md and many_graph.sh run
`bash verification/derive/peer6/m7/graph_deps.sh tmp/r91/cert.I76NX9Dw`.
GraphDeps.checked proves the reflected path remains valid in the
filtered column set and the corresponding successful result satisfies
its method bound. The combined checker reparses 558 masks over 1042
members. Of those 367 also exercise the prior projection. Removing
the Story.id route witness drops 45 declarations in 15 added families.
Route witnesses describe only evidence used for the 26 recovered paths.
A real schema migration must invalidate any other affected local or
fragment premises too. These are not whole-schema change simulations.
Global ID and record withdrawals drop 65 and 130 members respectively.
With both absent only proxy readers survive among collection operations.

    9023c37e694d9ec08de72fc5df7fff447d9d8ca7973ea0aefe4ccf464c890dde  graph_tests.json
    20c85754ba7b88aace302291b6d5a5cfe4c21f9e2487336eb42956f943de3b64  graph_lost.json
    fd618d67a19d407be398cebf39754b9ad1ad605957f137314be12d109bf5efd2  graph_rollback41.rbs

## Scope and mutation control
After many_graph.sh run
`bash verification/derive/peer6/m7/many_scopes.sh tmp/r91/cert.I76NX9Dw`.
A separate process evaluates the eleven pinned scope lambdas and uses
the same temporary tables and reflections. Dependent callbacks, validation
and real database contents remain outside this replay. Each operation
gets a fresh owner. Across 26 associations, 178/182 operations returned
normally. Nonempty record and ID writes both raised for Category stories
(nested path) and Comment taggings (collection source). Empty replacements
on fresh owners returned normally even there.

ScopeWrite checks the structural gate under the two public restrictions.
It is not a total success guarantee. The scope_filtered.rbs alternative
removes those four writers, leaving 1036 application members. The normal
return projection still has 1040 conditional members. Do not add the two
projections or treat either one as an authorization for a refactoring.

    e7e213769fd0db4462d5130059e2a1a4f220c7fb2dfeb9bd749b21bb014dba31  scope_results.json
    2f3db7211c492255492205a73f1d4b73da92c407ee5222ff5198d4a5adc75aca  scope_paths.json
    1224eb56cbdfa29bb60ee317b04d5c0d6ff41a42061d9f9ad30bcb9f761bc3fe  scope_filtered.rbs
