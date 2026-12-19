# Conditional assignment and branch exits

From the 5757d056 checkout with Shop installed, P is the absolute path to
this research directory. Use a new output directory.

    bash "$P/replay_query_branch.sh" /tmp/query-replay
    (cd test/fixture/shop && bundle exec ruby "$P/branch_ledger_test.rb")

Two independent synthetic fixtures. No application measurement.

* Three action/helper returns, no explicit arguments or fields in those
  three methods. With a scalar-only request witness, 0 to 3 String? results.
  Missing provenance keeps all three open. Under the standard unmodified
  query-only family, 0 to 3 results with a recursive alias (see sig/inputs.rbs).
  This changes coverage of inputs, not the number of slots. The stand-in
  value= method adds one argument and one return outside the experiment;
  neither slot is credited (3/5 total, three complete, one unresolved).
  Query and form body, defaults, path data and mutations must be separated.
  A GET verb alone does not establish this. TestRequest and Rack requests
  distinguish nil, text, nested parameters, lists and lists of lists.
  BadRequest on conflicting encodings can precede dispatch. The render
  contract here covers the JSON fixture only. Never promote these results
  to an unconditional declaration for the action.
* One writer, one formal, one return, one field and one generated reader.
  Unrestricted inputs yield a relational postcondition only. This is
  not proof that every input satisfies the method preconditions. With
  independent complete write and entry lists, the storage bound is
  Integer | String | nil. Keep the generated reader open until its
  implementation is checked. Do not infer a field from selected call sites.
  At the caller an ordinary assignment still evaluates to its right hand
  side when the writer returns an error. The checker replay exercises this
  distinction at consumers only, not the body of Entry.
* BranchLedger adapts a synthetic byte-position dispatch ledger and
  normal-result API contracts to the branch rule. The example shape follows
  the two exits of the Lobsters recipient writer. It uses no app names.
  Contract input coverage here is deliberately restricted. A dispatch
  ledger alone is insufficient. The normal result requires complete
  per-site contracts, including receiver coverage and a matching boot.
  Invalidate on API, dispatch, source or boot changes. Production bindings,
  callback effects, reflection, input type stability, implicit writers and
  public ingress are open obligations.

A separate Account fixture in branch_reader_test.rb links a writer and
generated reader at runtime. One explicit writer input and its return are
related generically even with open ingress. Track those separately from
the closed storage experiment: with an independently supplied complete
String-only caller inventory and the same write proof, the field and the
reader return move from 0/2 to 2/2 (String | nil). Open ingress retracts
both, and a new reader implementation invalidates its binding. Do not
add these numbers to the two fixtures above.

Live Shop copy with its sig directory removed (checkout 5757d056):

    bundle exec ruby -Itest "$P/branch_live.rb" scarp > /tmp/card-scarp
    bundle exec ruby -Itest "$P/branch_live.rb" steep > /tmp/card-steep
    ruby "$P/branch_live_compare.rb" /tmp/card-{scarp,steep}

Closed synthetic family only (one literal caller and a nil probe).
The boot ledger is constructed for this fixture, not a returned app
ledger. A representative non-strict error call is checked at boot;
the normal-result contract is a premise, not inferred from the probe.
Of four app methods including the reader, returns 1 to 4, inputs 0 to 1,
field 0 to 1. Fully specified 1 to 4, partial 0, unresolved 3 to 0.
Count the additional framework-generated model_name return as unresolved
in the generated file (one of seven to six of seven slots).
Calls 6 to 7 of 7; String#upcase reached on line 12, no other site changed.
Diagnostics and failures empty on both. Wall seconds and peak KiB (two
concurrent jobs) 21.009/160324 scarp and 30.930/470196 Steep.
Consumer display is projected on the second iteration only.

Open ingress variant: put GUARDED=1 before the branch_live command
on d7084628. Use GUARDED=1 NATIVE=1 on 14e2df92. Pass the four logs
(before scarp, before Steep, after scarp, after Steep) to
branch_guard_compare.rb. The class test before the only write uses
::String === candidate (standard Module#===). An integer supplied on
an empty instance leaves it empty; after a successful write, a rejected
write leaves the old string intact. The standard reader may run before
any write. Do not bind the public writer input to String. Keep its
existing normal return type and unknown argument. The native correction
does not project display. Its downstream String | nil in iteration two
is research-only. This extra return must not be credited to the patch.
The native fix accounts for class-body reader macros, not arbitrary
dynamic generation, inherited initialization effects or indirect reads
inside helpers invoked before a constructor write.
