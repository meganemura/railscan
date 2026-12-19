# Confined hash cells and public polymorphism

Run keyed_cells_test.rb with Ruby. On 8a522aff set P to the absolute
verification/inference directory and run
`POLY=1 PARTIAL=1 bundle exec ruby -Itest "$P/keyed_live.rb" scarp`
and repeat for steep. Save stdout and run keyed_compare.rb with both
logs. Also repeat the pair with CLIENTS=1 SITE=1. Omitting PARTIAL
is a negative control: attempting [X] (X) -> X on other adds two
diagnostics because the checker still uses Integer for the initial
hash. Do not deploy this as a general RBS contract.

Use literal String/Symbol keys and fresh outer identities. A copy of the
binding preserves identity, dup snapshots the outer cells. An unconditional
write replaces one cell, conditional writes join the old and new values.
An absent fetch raises KeyError, an absent index returns nil. An external
parameter is a symbolic value; a conditional returning x or 2 needs the
union of X and Integer. Unknown keys or escaping calls invalidate the
proof. Assume ordinary Hash operations, no reflection and no concurrency.

Synthetic Options on Shop, no hand-written app declarations. The eight
public inputs stay in the denominator. With no wrappers scarp emits 5/8
returns, Steep 3/8; two in each are wrong on x = "s". Partial projection
emits 7/8 and 1/8 symbolic parameters. Typed calls 14/14 unchanged.
26.314s/160248 KiB and 39.089s/473456 KiB.

With three wrappers scarp emits 8/11 returns, Steep 6/11. Four Integer
declarations disagree with execution: conditional, other, run, second.
Results after projection: 10/11 returns, 1/8 parameters, 11/19 total.
Complete/partial/missing 3/5/3 (scarp) and 3/3/5 (Steep) to 4/6/1.
Calls 17/17 and both empty-hash diagnoses preserved; restoration exact.
25.471s/160316 KiB and 41.288s/473800 KiB, overlapping runs.
The caller run uses Integer | String, number Integer. second is String
from substituting the argument into the stored cell. The checker sees
an untyped body for second; this is an independent conditional proof.
The incorrect general result for other was withdrawn. Existing raw
counts include the wrong returns, not verified successes. No rename
or official app measurement.

## Record fields with an open input

Run record_cells_live.rb on 83f89f15 using the same two checker
commands without flags. Pass the logs to record_cells_compare.rb.
An open query is a type parameter in the returned record; the two
storage components use generated declarations that include cold nil.
Recheck each symbol lookup and require agreement between the exact
field and the observed method body. Synthetic Payload: 3/12 to 9/12
including ctor void. Returns 1/7 to 6/7, arguments 0/3 to 1/3, fields
2/2. Complete/partial/missing 1/0/6 to 4/2/1. Typed calls 5 to 9 of
9 at lines 10,13,16,19, no diagnostic or failed files. Restoration
exact. 22.533s/160564 KiB scarp and 33.358s/470272 KiB Steep.
External wrapper inputs and cold remain open. Conditions include
no subsequent record mutation, exact calls, and complete writer
evidence. Generated signatures alone do not establish these.

Run record_cells_test.rb with the pinned LB app/models/search.rb.
Search#to_param has four dependencies at 1191/1207/1227/1247.
Do not promote the record when @q has no contract. The live case
uses an explicit input; a stored input requires its own provenance.

STORED=1 performs a separate experiment with an unknown persisted
query and two known siblings. Run stored_record_compare.rb on the
two logs. In this variant keep all fields in the denominator: 3/13
to 5/13 (returns 1/7 to 3/7, arguments 0/3, ivars 2/3). Complete
0, partial 1 to 3, open 6 to 4. The independent normal proof adds
page_value Integer? and order_value Symbol? only. All 9 call rows
unchanged (5 typed), zero diagnostics. 20.586s/160240 KiB scarp and
30.588s/458232 KiB Steep. The producer and both reads of q remain
unknown. Do not substitute a fresh type variable for a stored value.

### Join storage and fresh construction evidence

On 83f89f15 use record_cells_live.rb with STORED=1 FRESH=1. Keep
the generated @query union (Integer | String | nil), project only
the two immediate construction results. 5/15 to 9/15, 9/15 calls,
26.236s/160352 KiB and 39.787s/469812 KiB. Adding UNION=1 alone
is a rejected control: the declared generic record disagrees with
the union-typed field at line 7. Add UNION_FIELD=1 FAMILY=1 to
carry Item across initialize, the field, the record and its readers.
Run union_record_compare.rb and construction_family_test.rb.

Assume a closed ordinary constructor family. Check every explicit
new against the boot sites and the same unique write. Untracked new,
a reset, reflective access or incomplete observations withdraw this
projection. Keep the nullable default and use Payload[nil] only on
an exact Class#allocate with no subsequent reinitialization. This
depends on no escaping mutations and is not evidence of that premise.
All three flags must be set for the positive experiment.

Synthetic declarations 5/15 to 13/15 (returns 1/9 to 9/9, args
1/3, fields 3/3). Complete/partial/open 1/0/8 to 7/2/0. Two unused
public inputs stay unknown. Both checkers type 9 to 15 of 15 calls,
at lines 11,14,17,20,23,24. These record index operations still
lack nominal rename targets. No new diagnosis, original snapshot
restored. 29.930s/160528 KiB and 46.714s/469624 KiB. The template
parameter is not a product guarantee.

### A filtered parameter channel

Run from 063f4fc5 with P pointing to the absolute verification/inference
directory of this research branch. Run both checkers, saving stdout:

    bundle exec ruby -Itest -Iverification "$P/permit_record_live.rb" scarp > /tmp/p-sc
    bundle exec ruby -Itest -Iverification "$P/permit_record_live.rb" steep > /tmp/p-st
    ruby "$P/permit_compare.rb" /tmp/p-sc /tmp/p-st
    ruby "$P/permit_channel_test.rb"

The live fixture controls all callers. A controller helper returns the
result of a flat symbol permit. The second constructor passes a fresh
integer hash missing the key. The first slot read joins a scalar with nil
(missing, rejected, or cold). False survives. Use the alias written by
the StrongParameters contract after checking the source and boot tables.
The alias alone does not prove that a Parameters object was filtered.
The nominal input union also admits raw parameters and arbitrary integer
hashes. Never export the candidate without its site restriction.

The plan operation records dispatch obligations only. Recollect after any
change to boot, sources, scalar table, reachable constructors or writes.
The Prism write scan covers direct syntax including multiple assignment.
A closed writer and caller census
including reinitialization, external input, aliases, and indirect calls must
be supplied separately. The fixture checks ordinary dispatch by line and
name and leaves ambiguous evidence open. Record indexing need not supply a
rename target even when both checkers can type the result.

Set CHOICES=1 for both runs and the comparison to include two independent
membership tests. A stable read on the true branch of an ordinary string
list membership test can return a Symbol via String#to_sym. The fallback
is a symbol literal. Retain nil for cold reads. This assumes ordinary
equality, dispatch and stable inputs including the absence of intervening
mutations. Neither checker resolves the two conversion calls in the
fixture. Do not count them as typed calls or as rename evidence.

Add NUMERIC=1 to CHOICES=1 for a separate 13-slot fixture. The fourth
field needs a separate exact profile for the page key. In this experiment
it is a missing value, an ordinary string or a literal integer. This is
an assumption about the source of HTTP data, never a consequence of the
permit list. Check the RBS contracts of every normal to_i return and
the integer reset on the same field. An unaccounted source, a changed
profile or a nonstandard Numeric subclass invalidates that field and
the full record proof. The checker can use the resulting projection but
does not independently establish the conversion site.

Set OPEN_PAGE=1 alongside NUMERIC=1 CHOICES=1 to remove the numeric
witness without changing the source. Count only the argument, three
fields and six returns (10/13). Leave page storage, the page reader and
the entire partially known record out of the numerator. The checker
still resolves indexing a known key whose result is unknown. Compare
call kinds separately from expression results.

For the Lobsters source at 264d5897, run permit_plan.rb on the model
and controller in that order. The selector columns and half-open
expression spans (bytes) match the dispatch report 8f3c6a9d for all five
calls. Source correspondence does not establish a common boot.

The open plan links record members to direct writes. In the pinned
Search source, to_param reads bytes 1191, 1207, 1227, 1247. The
corresponding writes are 353, 482, 602, and the pair 729/760.
All four members stay open. The last pair needs the conversion profile.
The membership arms need repeatable reads. The first member needs the
constructor and dispatch evidence. All need an external write census.

Use SITES=1 alone with permit_record_live.rb and compare the two
logs with permit_sites_compare.rb. The extra public raw entry rejects
the class-wide join. At each direct projection, trace only the exact
constructor at that offset under freshness and standard dispatch.
Keep the class file and the external entry unchanged. Neither field
nor argument facts may be exported from this site-local certificate.

For the same experiment with local copies use SITES=1 COPIES=1
on the runner and COPIES=1 on the comparison. Trace the last receiver
back through a contiguous chain of local writes. An overwrite, branch,
mutation or escape breaks the chain. Keep a pair of byte offsets for
each use and its defining assignment. An independent raw constructor
remains in the denominator, as does a second external overwrite.

SITES=1 BRANCH=1 adds a conditional receiver with two allocation sites.
Run the comparison with BRANCH=1. Both branches must carry independent
dispatch and field witnesses. A missing else, a missing dispatch target
or an external arm invalidates the projection. A nullable filter result
already contains the absent-key branch.

SITES=1 GUARDS=1 and GUARDS=1 on the comparison exercise prefix exits.
A literal nil return joins normal results. A raise with a string argument
requires a unique standard Kernel#raise target and contributes no normal
result. Unresolved early returns and rescued bodies stay open.

SITES=1 READERS=1 and READERS=1 on the comparison follow a model
reader through argument-free forwarding calls. The controller and model
have separate dispatch witnesses. A repeated selector, a receiver
change or a missing intermediate target leaves that path open.

SITES=1 CYCLE=1 and CYCLE=1 on the comparison use a finite worklist
for the reachable argument-free equations, including both arms of
instance-variable guards. Expand a method once, but check every edge.
The normal result of a finite evaluation must come from a reachable
record projection. Require at least one leaf, check all leaves and
require the same stored field. This is a conditional upper bound. It
does not claim the call terminates or every syntactic edge is feasible.
Cycles without a leaf, missing arms, changed receivers and unknown
dispatch stay open. This extends the acyclic reader experiment above.

Use SITES=1 ALIASES=1 with ALIASES=1 on permit_sites_compare.rb.
Following the alias fact proposed in 1523 v10, capture the original
name, owner and source location of each copy. The initial experiment used a second Rails runner.
The live probe now runs directly after the original reflection runner
in the same Rails process and saves its PID and raw facts digest.
Reject a raw snapshot unless loading it through Facts produces the
exact digest of the workspace facts. Run both checkers separately.
A matching source between runs does not imply identical boot identity.
The alias table is a research adapter, not a dependency on a released
facts format. A missing owner or ambiguous matching definition fails
closed. The standalone copied_definition_test.rb exercises Ruby copying
a definition before replacement. The projection pass still declines
classes with duplicate definitions.

### Optional same-process observations

After the original reflection runner in capture_locations.rb has set
BRIDGE_FACTS and BRIDGE_LOCATIONS, load permit_boot.rb once, before
leaving that process. Set BRIDGE_PERMIT to the comma-separated model,
controller, helper and field names without @. For the pinned sources
use Search,SearchController,search_params,q,what,order,page.
The observer creates a sibling file ending in .locations.permit. Bind
it to the raw digest and PID from the selected capture and compare all
observations on matching boots. A different owner, source, method or
table invalidates any downstream assumption. A null writer observation
does not exclude indirect writes. The observer reports definitions
available at that time and cannot prove a call actually dispatches to
those definitions. No observer output is a product signature.

Run SITES=1 COPIES=1 BRANCH=1 GUARDS=1 READERS=1 CYCLE=1 ALIASES=1
with permit_record_live.rb and permit_sites_compare.rb. Also pass both
logs to permit_withdrawals.rb. This replay deletes individual observations
from the proof inputs, without changing either checker. Missing boot or
constructor evidence withdraws every fresh projection. Losing the table
leaves only the three absent-key projections. Removing the current
definition observation for value does not remove an independently
witnessed copy of its old body. Removing a copied selector withdraws
that selector's result. No global class type follows from these paths.

SITES=1 MAPPED=1 and MAPPED=1 on the comparison specialize the block
parameter per element in a fresh, nonempty array with a witnessed
Array#map. Join the normal element results only after tracing all
elements. Input paths remain in the certificate with offsets. Any
spread, opaque input, block write or missing target leaves that result
open. The entire Array[untyped] is excluded from the numerator until
the element has a concrete bound. The block inputs are conditional
research observations and are not counted as method arguments.

SITES=1 YIELDED=1 exercises the same binding through a model-independent
controller helper whose body maps an array and yields each element. The
outer block is checked separately per call. Add YIELD_TYPE=1 to emit a
conditional generic method for the helper only in the controlled fixture
with a closed call set. Pass the same environment to the comparison.
An arbitrary caller can use break to return a non-array value. When the
call set is open, or the block is outside the checked fragment, the
generic declaration must be withdrawn even if another individual
projection remains valid. This experiment assumes standard Array#map.

Combined replay: set SITES=1 BRANCH=1 GUARDS=1 COPIES=1 READERS=1
CYCLE=1 ALIASES=1 MAPPED=1 YIELDED=1 YIELD_TYPE=1 on the live runner
and the site comparison. Include all 35 method returns, 13 positional
parameters and one stored field. Count an array with unresolved elements
as unresolved. Constructor return void is not a Ruby return slot.
No block parameter observations enter this denominator.

SITES=1 PRIVATE_INPUT=1 binds an argument from every statically
enumerated invocation of a private helper. The live fixture supplies
the closed family and checks private visibility in RBS and the helper
definition at boot. Private visibility alone does not establish
closure. Unknown callers, indirect entries and changed dispatch revoke
the formal type. The nominal union is conditional on these call sites.

Add RETURN_EDGES=1 OVERLOAD=1 to PRIVATE_INPUT=1 SITES=1. Join all
caller inputs for the private formal but keep each call offset paired
with its constructor edge. Replaying only the narrower caller result
against one union signature produces a new diagnostic on both checkers.
Reject that combination. Partition by input only when every path within
a partition gives the same result. The Hash overload returning nil depends
on a closed, enumerated family of literal hashes missing the selected
key. Hash[Symbol, Integer] by itself proves no such absence. These
overloads must not be exported as public signatures. HELPERS=1
additionally projects the filter helper's own return at its definition.

PERMIT_API=1 inserts an additional snapshot after replacing only the
return of the generated Parameters#permit signature in the temporary
fixture. Check the loaded owners and original names of permit,
permit_filters and permit! and review their final expressions. The
assumed rule is for ordinary Rails normal returns with standard dispatch
and standard construction. These source checks are drift indicators,
not proofs of the absence of other exits. Do not count the API signature
as an application slot. The filtered body is checked before the app
candidate is emitted.

Rejected experiment (not a signature source): add GENERIC_INPUT=1 to
the private return-edge run with PERMIT_API=1 and HELPERS=1. Modeling
the constructor by an input interface with [] at :q loses the negative
key information of {page: 1}. KEYSET=1 restores nil at that site but
both checkers then infer Integer | nil for extract even when the
permitted input contains a string or false. Zero diagnostics is not
sufficient. Adding RAW_VALUE=1 restores the raw parameter alternatives
but these are too wide at the filtered sites and cause diagnostics.
All three experiments fail closed. The accepted position evidence and
the unresolved model slots remain unchanged.
