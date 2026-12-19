# Uninitialized observations from two different constructor paths

After reader_phase.md, from the repository root:

    d=verification/derive/peer6/m7
    LEAN_PATH=tmp/r91/orderlean lean "$d/ReaderBypass.lean"
    ruby "$d/reader_bypass.rb"

The allocation bit means an observable bypass with no intervening
initialization. The failed-guard bit denotes reachability of that
branch, and failReturns denotes a possible normal exit there without
a write. For this three-path model non-nil requires excluding bypass
and either excluding the branch or proving its dispatch cannot return.
Treat an unknown possibility conservatively as present. The criterion
is exact for this model alone. Use separate bits per receiver and
path before joining, to preserve correlations.

Across nine Ruby controls, three normal initializations return text,
three bypasses and one returning fail produce nil, and two failing
constructions raise. Macro and explicit reads agree. A custom fail
that always raises can retain the same result as Kernel.fail.
The proof assumes typed writes and excludes other escape and mutation
paths. It does not establish the reachability bits from Ruby source.
