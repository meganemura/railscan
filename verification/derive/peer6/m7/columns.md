# Column writes and nested normal exits

After record_origins.md and status_bindings.md, from the repository root:

    d=verification/derive/peer6/m7
    r=tmp/r91
    ruby "$d/column_projection.rb" "$r"/{wbfacts.json,ssource1,records2,cols1}
    bash "$d/column_validate.sh" "$r"/{envelope1,cols1}
    ruby "$d/column_read.rb" "$r"/{envelope1/libs,cols1}
    lean --run "$d/Columns.lean" "$r/cols1/checked.json"

checked.json 7ca236edac037b43e9a707e9fa45abe758635de5c8124fcb95b2e71a8e523a53

Replace only the final untyped by bool in 44 generated declarations
(36 class, 4 _Record, 4 _Shared). Leave two library declarations alone.
40 effective model methods across 20 hosts change. The four _Record
providers supply Leaf both ways and AuthorizationCode and DeviceGrant
singular. Shared declarations repeat these or other obligations.
No new authored slots. The 51-library validation and unchanged 613
authored effective definitions concern this reconstruction only.

Columns.normal depends on normal singular exits forwarding to the same
receiver's plural call, the plural exit reaching affected_rows == 1
and that comparison producing a boolean. A nonstandard adapter returning
an object with arbitrary == results invalidates this. No success or
mutation guarantee. A state change before forwarding is permitted.
The untyped argument envelope is inherited and does not prove a call
valid. Only normally returning admitted calls have the conditional result.

Check active body digests and 40 boot bindings independently of the
generated provider. Across 40 single binding cuts check all 1760 pairs,
81 affected declarations with multiplicity. A plural cut also removes
the singular result. Rebuild from the prior snapshot on invalidation.
Parser, lookup and host lists, active environment, absence of later
overrides, normal exit rules and RBS interpretation remain assumptions.

## Composition with three authored tails

After counters.md with the same inputs, inventory.rb from tx8 and
verification/targets/writebook at 45422f2, run in a fresh directory:

    bash verification/derive/peer6/m7/column_chain.sh tmp/r91/fullcols1

callers.json 5a88402fbf590cf873de0ca8ddb99412ca9a4c54333458eebd6d7da2dd5fd57f

Rebuild both projections. Re-read column evidence after adding
counter overloads. Check identical caller evidence before and after.
Among five sends in indexed app definitions, the AuthorizationCode
call precedes a tuple, so it gives no return rule here. The other
four belong to three tails. ApiToken record_use can fall through.
AccessToken record_use may also skip the final RefreshToken write
on a nil association. Both return bool?. DeviceGrant record_poll
uses its _Record provider and returns bool. Already counted at
85, 458 and 636. No authored gain.

ColumnCallers.normalExit applies Columns.normal to the last send.
An earlier write is a conservative dependency for the path. Its
state effects are unrestricted. A skipped guard or safe send produces
nil. Check 120 single-link cuts with 8 lost pairs. Reject changes
to result shape, safe navigation and missing targets by comparing
with an explicit three-path inventory. This tests exact projection,
not minimality of the proof dependencies. Source parsing, inventory
completeness, association range at the time of access, recognized
method bodies, forwarding and faithful lowering to Exit are assumed.
