## Recovering relation exits in an isolated Rails boot

The motivating source patterns come from lobsters/lobsters 264d5897,
app/models/tag.rb around line 50 and mod_notification.rb around line
61. These references do not establish either method's measured status.

Run ruby relation_cases.rb and ruby relation_exits_test.rb with Active
Record 8.1.4.1 and SQLite. For a real Rails boot of the synthetic models
use 5757d056 and its installed shop bundle, with P set to this folder.

    bundle exec ruby -Itest "$P/relation_live.rb" scarp > /tmp/r.scarp
    bundle exec ruby -Itest "$P/relation_live.rb" steep > /tmp/r.steep
    bundle exec ruby "$P/relation_compare.rb" /tmp/r.{scarp,steep}

The runner copies Shop into an empty temporary directory and removes
that copy's signatures before regenerating. Fixture configuration for
unrelated model types stays unchanged. It reads two actual relation
objects at boot, under the assumption of stable scope result models and
method lookup. A select block keeps only model instances. Subsequent
attribute writes can raise, but the final untouched block input remains
that same model on normal return. A filter_map with a single record
factory and a nil rescue keeps only the truthy model outcomes. A unique
conflict on part of the search key can raise RecordNotFound instead of
RecordNotUnique. This propagates out and adds no normal result. The
create! variant exercises both dropping and keeping a row.

Use the checker's implicit nil mode on every measured path. Without it
first on an empty array lost nil, contradicted by the SQLite witness.
The second round only projects nullable caller results. Named positions
in the three seed methods and both callers go from zero to five typed
returns. Include visible? for all six explicit methods. No inputs are
recovered out of six. The generated score reader, writer and associated
storage stay unresolved. Count calls across both files without filtering.
Neither the rest of Shop nor the motivating real application is measured.
The fixture signature editor is not a production adapter. Discard proofs
on source, schema, scope, owner, framework or dispatch changes. Proofs
require no intervening redefinition and a single observed model per
scope, including subclasses and any extension methods.

### Constructor followed by a receiver-returning method

Repeat the three commands with CONSTRUCT=1, and run
ruby relation_constructor_test.rb. This is a separate nine-def fixture,
motivated by hotspot_doc.rb around line 67 in the same checkout. A
successful relation map constructs a different model, invokes a boot
resolved instance method with an unconditional self tail and then
returns the constructed model. The first caller is nullable. Reject
unobserved enumerable origins, alternate exits, subclasses and different
lookup. The motivating tokenize(comments) has an open input and is not
classified as a relation simply because it calls map.

With the constructor extension, the existing prepare body returns self.
Seven further singleton results are recovered, including Array[Alert]
and Alert or nil. Inputs stay open. Both checkers report 37 then 38
typed calls of 42, with no diagnostics on the two files. These results
are synthetic. The original five-return replay keeps its own denominator.
