# Independent reversal of two generated RBS edits

After request_search.md and toggle_status.md:

```sh
ruby "$d/request_merge.rb" "$r/callback" "$r/request" "$r/toggle" "$r/merge"
ruby "$d/effective.rb" "$r/merge" "$r/merge/effective" logger forwardable tempfile
cmp "$r/request/effective/effective.json" "$r/merge/effective/effective.json"
```

848 files compared, 45 changed lines in 39 files, with both features
in leaf.rbs. Each changed line can be restored independently in either
direction. RequestMerge.commute proves the line-level property on
validated inputs. Reverting just the expected output of any nontrivial
edit while retaining its evidence fails the checker. Require unchanged
line positions and exact file list. This does not prove independence
of method semantics. Rebuild definitions for all 45 edits and check
the effective save results as well as the 613 authored declarations.
Keep both sets of external assumptions, and repeat the checks after
any source or environment change.

- merge.json 174606f2e3574cd38789f4c2d302ef7bfd8605b9ef2264980af198e7e17e0a29
- effective/effective.json 66003507dd0c1ec051fb532cdccafbd1848bd7b658e3cf94c06266a9b2bb7628

For the joint replay with an empty output directory name, use the
ScopeRead environment. The following is the local archive layout.

```sh
d=verification/derive/peer6/m7
LEAN_PATH=tmp/r91/host1:tmp/r91/viewproof1 bash "$d/request_replay.sh" verification/targets/writebook tmp/r91/{targs5,rolefull2/final,cbtuple1,macroproof,joined2/certificate.json,scope_read1/scope.json,reqall1}
```

Arguments after the app are the template_args output, final authored
projection, callback snapshot, pinned Rails sources, joined certificate,
scope inventory and a fresh output path. See fts.md, form.md,
template_reader_path.md, request_search.md and toggle_status.md for
the component preconditions. The first 66 sites use the pinned prior
ledger. The three missing hosts stay open.

SearchAlias checks the raw alias line in the merged output independently
of the Ruby RBS decoder. It requires the exact emitted grammar, order
and trailing newline. It proves exact membership for scalar tags and
coverage for inductive inputs. Recursive element conformance is still
a premise on values. Seven replacement controls fail.
