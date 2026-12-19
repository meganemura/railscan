# Grouped size at an iteration point

After writer_replay.sh, from the root:

    bash verification/derive/peer6/m7/thread_size.sh tmp/r91/bypass16

    bb3f5183315c777e8b88656859d8bfaaec2375aaf9769ec30821023186ea094e  thread_size.tsv

The HTML show route wraps the collection at stories_controller.rb:645.
Story view line 102 calls each_thread. The wrapper indexes the collection
at line 54 before yielding at line 57. The view tests @comments.size at
line 186. Under ordinary array and relation dispatch, successful [] loads
a relation through records. ThreadSize.inside proves integer observations
on repeated visits, even with arbitrary modeled post-observation effects.
The pre-observation interval must preserve safety and the view must still
refer to the same wrapper. These facts are assumptions, not inferred from
template positions. Raising paths need not complete the visit.

ThreadSize.criterion is exact for the stated API model (ordinary synchronous
counts, no custom query overrides). complete checks nonempty finite
alternatives after deterministic effects. The six controls start with
all six kind and load combinations. Three issue local RBS fragments and
three withhold. A missing inventory always withholds. These are conditional
call facts, never a global declaration or new authored slot.

The synthetic SQLite fixture executes the pinned wrapper. A reset after
each size observation still permits all three inner Integer results while
the final size is a Hash and the wrapper raises. Reset before observation
gives three Hash values. An empty loop gives no observations and leaves
an unloaded grouped relation. No-reset gives three Integers and an Integer
afterward. The fixture exercises a subset of the model, with no app boot.

## Thread windows before the final check

    bash verification/derive/peer6/m7/thread_window.sh tmp/r91/bypass16

    3f2d2e851ce0dc0803e0e0045249c51be08f42e6e0df846b94582983de265152  thread_window.rbs

This is a call-specific alternative to the historical block argument
Comment? on StoryThreadWindow#each. It must not replace the general RBS.
For a fixed list of Comment values and distinct story keys the window
widths are bounded by counts of disjoint partitions. ThreadWindow.typed
proves that each local index below the window width selects a present
Comment. This does not require sorted rows or a successful final check.
It does not establish that the selected comment belongs to the right story.
For a nonempty window its first read is present. Peeking one past the end
can still return nil. The SQL count must refer to this same stable list,
and each width must be nonnegative and bounded by its partition count.
Ruby hydration must preserve the selected value. Template dispatch,
cursor extraction and SQL alignment are assumptions. The return Integer
uses normal Integer#times completion with no nonlocal block transfer.
The Lean theorem concerns the argument, not the printer or the return.

The real wrapper on synthetic rows with up to five entries and six key
orders gave 444 completions and 1740 final-check exceptions without a
nil yield. A repeated key on [1,2,1] and a shortened backing list each
produce a nil before failure. A block break can return a Symbol.
These controls are not counted as app derivations.

## SQL projection evidence

The same script extracts the pinned count projection and runs it on
364 synthetic sequences in SQLite using ActiveRecord. Select the rows
in id order. Lean recomputes counts over the actual decoded array,
compares all 1641 rows and rejects an increment to each individual
width. ThreadPartition.present derives the cursor and width bounds
from alignment and distinct story keys. The key history is newest first.
The recursive query, full app ordering, type casts in production and
stability between observation and use remain assumptions.

    2e97e69a626c568eb3f575fc0e47e0bacf25fe7e8bc140ab6bf6cb670689b9af  partitions.json
