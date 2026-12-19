# Reader reachability cost

Run with the same Ruby and project bundle from each checkout. P is this
research directory. These synthetic families do not measure real apps.

    bundle exec ruby -Ilib "$P/reader_index_equivalence.rb" > /tmp/output-A
    for n in 500 1000 2000; do
      bundle exec ruby -Ilib "$P/reader_index_bench.rb" "$n"
    done

Repeat under the second revision with output-B and compare with cmp.
Reopening, a missing external ancestor, a cycle, a module reader, dynamic
names, unrelated classes and a fixed-seed hierarchy give byte-identical
family order, reader membership and variable decisions (24533 bytes).
The original scan visits every unrelated class per field. Building the
reverse index once costs the sum of the ancestor chain lengths in space.
A deep chain still has quadratic worst-case storage. The family query
returns a copy so callers cannot corrupt the index. No precision change
is intended. Test with wide hierarchies separately from deep ones.

| classes | d7084628 (no reader check) | ff0b00fc | indexed |
|---:|---:|---:|---:|
|500|0.032|0.260|0.035|
|1000|0.091|0.911|0.110|
|2000|0.161|3.147|0.169|

Seconds in Assigned.variables, single runs, concurrent unrelated tests.
At 2000 classes process peak RSS 43288, 42852, 43076 KiB respectively.
All classes have a constructor write and the same field name.

The first indexed revision is 9b323953. Its successor f22f671c uses a
direct child list per superclass, walks it iteratively with a visited
set, and restores class order. Compare the same decision fixture before
timing. With unrelated classes, 0.068/0.148/0.265 s at 500/1000/2000.
Worst case for the first index:

    for n in 300 600 900; do
      bundle exec ruby -Ilib "$P/reader_index_depth.rb" "$n"
    done

Construct a chain and query its root once. Elapsed times in seconds:

| depth | transitive | direct |
|---:|---:|---:|
|300|0.304|0.010|
|600|1.189|0.052|
|900|3.327|0.042|

At 900 peak KiB 41220 vs 33744. The direct representation avoids
materializing all descendant sets, but repeated lookup of a root with
many descendants still requires traversing and ordering those descendants.
These are research comparisons, not changes to the official H14 baseline.
