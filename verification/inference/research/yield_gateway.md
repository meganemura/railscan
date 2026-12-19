## Instantiate a tail yield at each call

Use the same fixture and environment as branch_gateway.md. Run
yield_relation_probe.rb scarp and steep with bundle exec ruby -Itest.
Repeat with OBSERVE=1. This isolated experiment supplies alternative
probe signatures. A generic optional block provides the yielded receiver
to the checker but the enclosing expression still has an unknown result.
Requiring the block creates a diagnostic at the omitted block call.

The application experiment supplies no signatures for its own class.
For each variant run yield_live.rb scarp and steep in the same way,
saving stdout as separate logs. Compare the pair with
yield_live_compare.rb VARIANT SCARP_LOG STEEP_LOG.

| VARIANT | Environment | Before | After |
| --- | --- | --- | --- |
| live | no switches | 1/10 | 7/10 |
| receiver | CHANGED=receiver | 0/11 | 1/11 |
| exit | CHANGED=exit | 1/10 | 1/10 |
| prefix_base | PREFIX_CASES=1 | 1/19 | 7/19 |
| prefix | PREFIX_CASES=1 PREFIX_EDGE=1 | 1/19 | 9/19 |

The final two rows cover fifteen results, two inputs and two fields.
Changing a descendant withdraws the block's method lookup and dependent
positions. The constant block stays independent. An early return from
the producer defeats the single-yield premise. Public input and storage
that depend on it remain unknown. Neither a break nor an omitted block
is interpreted as a normal block value. A wrapper with an unconditional
yield after a prefix requires ordinary required positional arguments and
no competing exit. The prefix can raise. No result claims termination.

Require complete boot lookup, current lexical definitions, stable dispatch,
one compatible invocation and a current checker result for the nested
method. Rebuild on changes to source, boot facts, dispatch, method
results or the set of receivers. Lack of a loaded class or a later
method replacement can invalidate this conditional experiment. Log
records are candidate steps; compare the complete final signatures.

For the closed variant add PRIVATE_CASES=1 to prefix. Move both
producers into a private section. The original parameter inference
can now close both inputs, all writes to @key, and the nullable reader.
The denominator stays at nineteen. OPEN_CASE=1 varies one input using
an environment lookup. CHECK_FROZEN=1 checks identical status, output
and error streams after each arm. Use it with prefix to compare diagnostics.

| VARIANT | Additional switches over prefix | Before | After |
| --- | --- | --- | --- |
| closed | PRIVATE_CASES=1 | 5/19 | 13/19 |
| env | PRIVATE_CASES=1 OPEN_CASE=1 | 5/19 | 13/19 |
| nullable | NIL_EDGE=1 | 1/19 | 10/19 |
| literal | NIL_EDGE=1 LITERAL_EDGE=1 | 1/19 | 10/19 |
| guard_env | NIL_EDGE=1 LITERAL_EDGE=1 GUARD_ENV=1 | 1/19 | 10/19 |

The environment read has type String or nil. It widens the private
input without erasing the nullable field. With NIL_EDGE, join every
bare return or nil return with the block result. LITERAL_EDGE skips
only the first guard when it tests a required parameter whose actual
is a string literal. The observed return of held changes from String
or nil to String. Replacing the actual with an environment read
restores the nil alternative. This exclusion is local to the call.
Run ruby yield_edge_test.rb for reassignment and competing exits.

For combined signatures use RELATION=1 PREFIX_CASES=1 PREFIX_EDGE=1
NIL_EDGE=1 with LITERAL_EDGE unset. Repeat with PRIVATE_CASES=1
OPEN_CASE=1. Compare the two checkers for each run using
ruby yield_signature_compare.rb SCARP_LOG STEEP_LOG.
The baseline, generic relation only, direct projection only and
combination cover 1, 4, 10 and 13 public slots out of 19. With private
producers and an environment input the counts are 5, 8, 14 and 17.
The two remaining results are a nonlocal break and a missing block.
The generic result is a quantified relation, not a concrete class.
The checker probe uses each generated signature with the same class
source. No app signature is supplied by hand. Compare diagnostics
separately from full application checking.

Do not combine LITERAL_EDGE=1 with RELATION=1 for adoption. It is a
negative experiment. Both checkers then reject the narrowed held result
because the generic contract admits nil. Keep the narrower proof local
until the checker can verify it. Any change to the producer, lexical
owner, dispatch, yield site, host set or method result requires replay.

For the private environment case also set BREAK_EDGE=1 ABSENT_EDGE=1.
Run the comparator with BREAK_EDGE=1. Counts become 5, 8, 15 and 18.
A single literal break in the caller's direct block returns its value
from the send. The yielding method itself does not return that value
by normal completion. The missing block has a separate exception
record and stays in the denominator. Check both observations by calling
the generated fixture, including an outer block that is not forwarded.

Replay a matching log with INPUT=LOG PREFIX_CASES=1 PRIVATE_CASES=1
OPEN_CASE=1 bundle exec ruby -Itest PATH/yield_absent.rb CHECKER.
Compare candidate lines from both checkers. For this synthetic fixture
the optional generic signature leaves the body of empty unknown even
with a declared bottom result. Separating the required block case from
the no-block overload () -> bot makes the checker infer bot too.
The missing-block witness comes from the observed unconditional yield,
not the declaration. The total remains 18 value slots plus one
exception-only result out of 19. Do not use bottom to fill unknowns.
This standalone replay assumes the original boot and exact source.
