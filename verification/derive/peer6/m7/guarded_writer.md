# Guarded storage with open inputs

After reader_phase.md, from the repository root:

    d=verification/derive/peer6/m7
    LEAN_PATH=tmp/r91/orderlean lean "$d/GuardedWriter.lean"
    ruby "$d/guarded_writer.rb"

For the single cell transformer, guardCriterion gives an equivalence.
Starting with any nullable valid cell, preservation over arbitrary
finite inputs holds exactly when the guard implies membership on every
accepted input. In the particular transformer rejection retains the
previous cell. With an initial payload, fromPresent also covers non-nil
reads after each call. At construction fromNew admits the missing cell.
localCriterion generalizes to any one-step transformer and requires all
valid initial states. A property of only reachable states can be weaker.

Store, setter method result and assignment expression are different
projections. On a normal failed check a direct method call returns an
error object and assignment evaluates to the candidate. Neither is
the reader contract. The independent Ruby control checks 781 histories
through length four including false, nil and a String subclass. A writer
that stores before checking can return the same error and violate the
invariant. This is a synthetic control, with no application coverage
credit. Assume ordinary membership tests, faithful control flow, normal
completion and complete writes. A mutation before an exception or a
reentrant observer needs an explicit intermediate transition. The
guard does not prove a closed input type or authorize renaming.
