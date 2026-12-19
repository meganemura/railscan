# M3 optional boot evidence

Run the tests with Rails 8.1.4.1 and MRI 3.4.8. Follow origin_read.md.

```sh
ruby "$d/snapshot_test.rb" "$r/helper_fixture.json"
ruby "$d/snapshot_runner_test.rb"
CHECK_ORIGIN=1 CHECK_SNAPSHOT=1 ruby "$d/host_app.rb" "$app" "$r/flow/sites.json" "$r/wbfacts.json" "$r/host/grid.json.plan" "$r/steps.json" "$r/snap" "$r/rails"
```

- view_snapshot.rb 50f08408694eab5f87aa1319fcefd54bccf1d1a48531d7faa36062e81c27f41c
- snap/snapshot.json 5b14f3e2f3f3d181e875ff55637d789c65f33b297f8b36be2f5ced635b669f88
- snap/snapshot.origin 365c3c4cdb4bce02c0ec7f08aa286a7762c4f467f77579b4e2d28f015a2984e4

A disposable Rails application invokes the real Rails runner with a
fixture writer twice. The facts bytes agree. A separate fixture yields
10 matches, one hidden method, one replacement and four missing hosts.
The reconstructed replay uses synthetic controller names in memory.
The collector enumerates 1148 candidates, including 1020 required rows.
Missing identities never become positive evidence. Re-reading the 1020
rows produces byte-identical OriginPool input to the direct comparison.
Reject mismatched facts hash, a dropped row and a duplicate.

For a dedicated measurement only, use absolute paths in a disposable
application worktree, with the standard runner and request as inputs.
Use fresh paths for facts and snapshot. No production library change.

```sh
SIGFACTORY_VIEW_SNAPSHOT="$snapshot" bin/rails runner "$probe" "$runner" "$facts" "$request"
```

Collect only after the standard writer finishes in that process. Calling
view_context_class may lazily initialize application state. This records
the resulting lookup, without proving stability or body alignment.
File hashes describe current files and may differ from loaded bytes.
Host aliases or duplicate named objects abstain. Treat the side file as
private. Preserve facts, snapshot and source revisions together.
