# Numeric projections at a call boundary

Run from ff0b00fc with P set to this inference directory:

    ruby "$P/normal_arithmetic_test.rb"
    ruby "$P/numeric_boundary_test.rb"
    PROTOCOL=1 bundle exec ruby -Itest "$P/normal_arithmetic_live.rb" scarp > /tmp/n-scarp
    PROTOCOL=1 bundle exec ruby -Itest "$P/normal_arithmetic_live.rb" steep > /tmp/n-steep
    ruby "$P/numeric_compare.rb" /tmp/n-{scarp,steep}

Remove PROTOCOL for the downstream-only experiment. Add PUBLIC_READER=1
to PROTOCOL=1 for the negative control and run numeric_reject.rb instead.

A synthetic Rails example follows the page-offset pattern. A public
reader may return nil before the first write. Integer arithmetic with
a nil receiver raises before reaching the private callee. Record the
exception separately. Only the normal path supplies an Integer at the
argument. The experiment assumes standard scalar conversion, an
exhaustive private caller list and no additional writes to the result.
The protocol variant checks core RBS for the supplied closed entry
manifest (String, NilClass and Integer), not arbitrary public callers.
An object returning 2.5 from to_i violates this premise: multiplication
yields a Float. Discard the downstream proof too if the input requirement
cannot be established. The protocol is not unconditional.

| projection | declarations | returns | parameters | fields | complete/partial/open | typed calls | diagnoses |
|---|---|---|---|---|---|---|---|
| baseline | 2/10 | 2/6 | 0/2 | 0/2 | 1/1/4 | 6/10 | 0 |
| downstream | 7/10 | 5/6 | 1/2 | 1/2 | 4/1/1 | 6/10 | 0 |
| protocol | 9/10 | 5/6 | 2/2 | 2/2 | 5/0/1 | 8/10 | 0 |

Count initialize void, the two generated readers and both ivars.
Typed calls gained to_i and ==. Elapsed s and peak KiB (scarp/Steep)
22.287/160380 and 32.201/475804 downstream, 22.468/160488 and
33.123/474292 protocol. The negative control projects the optional
page reader globally. Both checkers add a diagnostic at line 9
(Integer | nil lacks subtraction). Reject that overlay; do not remove
the diagnosis or assume cold calls impossible. Original calls and
diagnostics restored after removing each overlay.

## A fresh receiver does not remove cold reads

On 83f89f15 run the same live script with PROTOCOL=1 READY=1
PARAMETRIC=1 CLOSE_RETURNS=1 and pass both logs to ready_compare.rb.
The additional allocate and two factory wrappers change the denominator.
The new baseline already types the constructor input as String from the
two new sites. Keep that restriction. Count each method once including
initialize void, both readers and both fields, excluding the synthetic
constructor declaration from the app count.

An interface intersection either fails to narrow or redirects page to
an interface (order dependent). Reject both. A default nullable parameter
on Window with new returning Window[Integer] keeps both reader targets.
Run a second pass over direct wrapper bodies and record each message
offset and exact target. first_page refines Integer? to Integer and
advance goes from untyped to Integer. Keep cold open: a fresh allocation
does not prove what a later alias can observe.

Synthetic declarations 6 -> 11 -> 12 of 13 (returns 4 -> 7 -> 8 of 9,
arguments and fields each 1 -> 2 -> 2 of 2). Complete 4 -> 8, partial
0, missing 5 -> 1. Both checkers 13 -> 14 typed of 16; only line 21
changes dispatch status. Line 9 subtraction still fails (the displayed
receiver changes to Number). Removing the projection restores both
diagnostics and the original calls. Full replay scarp 26.153s/160756
KiB, Steep 41.673s/488968 KiB. Conditional only: assume exact standard
new, closed inputs and writes, no inherited construction, no reader
override or mutation and no other specialization. The runner samples
method owners and values, not completeness. No rename evidence.
