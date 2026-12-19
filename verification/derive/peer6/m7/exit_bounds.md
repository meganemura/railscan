# Normal exit inventory

Run origin_read.md at this revision with a fresh source directory.

```sh
ruby "$d/exit_bounds.rb" "$r/source/exits.json" "$r/fdom" "$r/source/bounds.json"
```

- exits.json 0f2699407511a83840d28c7923c5a1ca5e7d6833dbde7d8a745350ab1acdb9a0
- bounds.json 4d0351cba27a89fc2b433a18cf73d85a38feb2e9812204ae06f894a39cea8a95

Record the immediate producer before every leave of the 34 helpers
in the expanded isolated profile. Of 40 exits, 35 are sends, three
push nil, one reads a local and one has a join label. No exception
table entries. Conditional upper bounds fit 32/34 signatures, dropping
to 27 if nil is removed from every allowed result. The local and the
join are deliberately unknown. ExitBounds.normal proves membership
under complete exit coverage and valid supplied API bounds on actual
receivers. The script enumerates contract assumptions by selector.
It cannot prove dispatch, control flow, block effects, availability of
all normal returns, or that an immediate producer was executed on
every path. Do not treat this as certifying arbitrary methods by name.
Next inspect the shared short-circuit label and the returned argument.

Run `lean "$d/JoinReturn.lean"` for the two outstanding model rules.
can_edit? uses two branchunless edges to one leave. Its first result
must exclude nil. Negation must yield a boolean, and editor_of? must
also return a boolean. A nil first operand is a counterexample.
For highlight_searched_content the alternate path reads local index 5
(content in the four-local layout). Require the original optional text,
an unchanged binding and an optional text sanitizer result. Both rules
hold under these premises. No automatic alignment of these two bodies
or independent certification of the premises is claimed. Keep the
automated exit check at 32/34.
