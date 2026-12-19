# Direct and signed inputs

After constructor_inventory.md use a fresh destination.

```sh
ruby "$d/signed_input.rb" "$app" "$r/templates" "$r/keywords/inventory.json" "$r/signed"
```

- contracts.json b009f9c322fe207fc58da1907c43cd74b9b999d367fc38defb234ac2b594717f
- sites.json 73623b69ed7167e0dbbe98e604a27f70c1652accd2d5aae528cecda58ae48c75

Two direct inputs use a helper premise and a literal. For the third,
assume that normal verification and decoding select an unchanged
payload from a history of eligible messages for the specified purpose.
Include historical issuers and rotations. No cryptographic guarantee
is derived here. SignedInput.necessary characterizes the invariant
exactly when every matching entry is possible. If eligibility is
overapproximated this is only sufficient for actual executions.
SignedInput.preserve allows unrelated issuers with arbitrary values.
SignedInput.mixed shows that one same-purpose nonstring defeats the
universal result. Withdraw the signed path if provenance is lost.
Keep the direct paths. SignedInput.read uses ordinary constructor
dispatch and assignment and an unchanged field through the reader.
The pinned source mapping, RBS synthesis, helper contract, exact
class receiver and verification semantics remain external. The
implicit block in the generated signature supplies no result evidence.
Conditional coverage 89 → 91 → 92 / 140. Three mutations refused.
No new authored slots or safe rename conclusions.

## Joining the evidence

Use the preceding outputs and the variables from constructor_inventory.md.

```sh
ruby "$d/site_partition.rb" "$app" "$r/wbfacts.json" "$r/keywords/inventory.json" "$r/joined/joined.json" "$r/factory_checked/rows.json" "$r/keyword_flow/edges.json" "$r/json_input/schema.json" "$r/templates/sites.json" "$r/signed/sites.json" "$r/partition"
```

audit.json 111e25d6c7fead525760e8bde88fb367a6c522261655d039a66522386e05ed0a

Fresh Prism scan of all 140 syntax sites. The first attempt failed
because Struct.new with an immediate instance constructor shares byte
822 and the selector new in test/helpers/searches_helper_test.rb.
End offsets 899 and 921 distinguish them. Both stay in the 48 missing.
Map older keys only if unambiguous. SitePartition.exactCover checks
both inclusions with no repeated keys. SitePartition.unique separates
retained entries from missing sites. Seven negative cases include the
old collision. SitePartition.survives characterizes cuts on supplied
dependencies. Removing history, handler or dispatch drops 1, 13 or 92
sites respectively in the Ruby projection. These are group-level cuts.
This audit assumes successful upstream replay and stable input files.
It does not prove dependency completeness, source extraction, feasibility
or that all evidence holds together under a single Ruby environment.
