# Virtual attributes from Rails declarations

After reader_source.sh and search_exit.sh on the pinned Lobsters source

    d=verification/derive/peer6/m7
    o=tmp/r91/bypass9
    bash "$d/attribute_sites.sh" "$o" tmp/r74/fix/candidate.rbs
    rbs -I "$o/attributes.rbs" validate

Omit the optional last candidate argument to run without a historical comparison.
Use ActiveRecord and ActiveModel 8.1.4.1 and SQLite3. The isolated synthetic
classes run against a new in-memory table, never the application database.

    7ca5b698d74b32f46e45d9f42c1d1c346a1c69c115dbdb2031568f362ad7b85e  attributes.json
    8ffb88917a787b22568a478896aeccd4f190ea1bb34ec824ba81645e2a356d88  attributes.rbs
    745bfb23e17ff7ebee236b55c59ece61aaa777b8ca5d4558236c6c6ebb863502  probe_attributes.json

The snapshot has eleven direct class DSL declarations, all absent from
the corresponding tables (five boolean, three integer, three string).
Three explicit receiver calls are document lookups and remain in foreign.json.
22/22 projected instance reader and writer declarations, separate from the
33 reader and 1143 historical slot inventories. No owner/name overlap with
the comparison files. 44 overloads are not 44 more methods. Unknown public
dispatch or cast semantics revoke the pair. No boot identity proof.

Use exact generated methods and only primitive nil, Boolean, Integer and
String arguments. Assume the normal writer returns the input object and the
stored value when read meets Cast, including any loaded SQL alias. Exceptions,
custom conversions, subclasses overriding operators, serialization, mutation
of stored values and replacement methods require separate validation.
allReads checks abstract histories. written relates writer input, writer
result and later readable value. Cast deliberately overapproximates some
contents. No general Rails implementation proof. A false default cannot
exclude a later nil. 165 synthetic transitions check the parsed overload
and reader types, with 100 different returned and read values.
Defining new attributes after generating methods on one test class caused
missing methods. The harness now defines the entire class before first use.

## Paired writes

    bash "$d/topic_vote.sh" "$o"

TopicVote.controller uses the stable story-mode yield evidence, the existing
last-write fold with story_id as key, and a pair of normal attribute writes.
The missing lookup case assigns nil to both fields. It assumes a loaded
integer headline_id, typed rows, standard Hash and values_at, and no
interference between writes. A failed second setter may leave partial
state. There is no transactional guarantee. The old field histories are
separate. No claim of executing either actual Rails application method.
The four synthetic transitions exercise absence, hit, repeated key and
subsequent miss on one object.

## Same-process identity controls

For each of 22 methods, save the bound public method on a synthetic receiver,
shadow on its singleton class, remove the shadow, replace on the original
generated module at the same arity, then restore. All 44 substitutions must
fail the identity check. The second group would pass owner and arity alone.
The first trial captured before creating the singleton class. After removal
the bound method comparison still differed, so capture after fixing the
lookup class. Changing the lookup class in production requires a fresh check.
Synthetic baselines are not valid on other receivers, classes or boots.
This does not test the actual application or prove semantic equivalence.
