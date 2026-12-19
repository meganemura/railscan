## Fresh arrays across private calls

From e8bc7be5 with Ruby 4, set P to this verification/inference folder.
Run bundle exec ruby "$P/fresh_append_test.rb". Repeat the following
commands with each environment setting below, applying it to all three.

    bundle exec ruby -Itest "$P/fresh_append_live.rb" scarp > /tmp/a.scarp
    bundle exec ruby -Itest "$P/fresh_append_live.rb" steep > /tmp/a.steep
    bundle exec ruby "$P/fresh_append_compare.rb" /tmp/a.{scarp,steep}

The synthetic app starts with no app signatures, eight untyped returns
and four untyped inputs. No block is declared in the source. Generated
optional untyped blocks stay untouched. No ivar is present.

* No flags. Homogeneous arrays lose position and cause three diagnostics
  at the original first and last reads. Reject this proposal.
* TUPLE=1. A fresh literal crosses a private keyword call. Append returns
  the original array extended by one element. Its unique reference lets
  the interpreter replace it by the resulting sequence. Derive five
  returns, including the first nil and distinct Integer and String tails.
* TUPLE=1 GENERIC=1. Treat an arbitrary argument as an opaque variable,
  including false, nil and containers. Both boundary and build become
  polymorphic from Value0 to [nil, Value0]. Seven returns and two inputs,
  9/12 slots, seven fully typed methods and one open. No diagnostic.
  Build still has an untyped body in the checker. The positive evidence
  comes from the source trace, not from acceptance against untyped.
* TUPLE=1 GENERIC=1 EFFECT=1. Only under a closed private dispatch
  hypothesis, infer a separate pre/post relation for insert. Projecting
  it as an ordinary tuple-changing RBS produces two diagnostics. Both
  checkers still see [nil] after append. Reject the projection. No
  diagnostics were dropped and the three slots stay in the denominator.

These results are conditional on standard Array methods, stable call
targets, no hidden aliases and no escape during construction. A second
use of an array argument, an unknown operand, an assignment expression
as a call, or recursion on the evaluation stack stops that evaluation.
A second direct private call withdraws the single-site effect. On source,
boot or dispatch changes discard the proofs. The RBS edits are specific
to the replay template. No product results or rename proofs are emitted.
