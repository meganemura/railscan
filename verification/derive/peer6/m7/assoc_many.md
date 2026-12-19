# Collection projections
After assoc_chain.md run
`bash verification/derive/peer6/m7/assoc_many.sh tmp/r91/cert.I76NX9Dw`.

For 65 top-level has_many sends, 39 direct bindings have pinned target
and integer FK evidence and implicit integer primary keys. Emit four
conditional members per binding. For the remaining 26 (14 through,
six scopes, four schema mismatches, two other options), keep only the
nominal proxy return under ordinary generated ownership. These do not
claim target element types. Their fixture checks generated owner names
only, stripping options. No claim that the scopes can run successfully.

The 182 additions give 962 application members plus two auxiliary members.
This is 182/260 potential methods under this four-method inventory.
The static body inventory is unchanged. None of the counts are product
acceptance. The original 782-member provenance graph excludes this delta.

* Require unmodified generated methods and resolved AR 8.1.4.1 semantics.
  The proxy reader assumes standard proxy construction and reset_scope.
* A loaded unsaved child gives a nil ID. An unloaded reader can return a
  cached array which a caller can poison. Only retain Array[Integer?] with
  evidence for all target IDs and all writes to that array, including
  aliases. Default unknown state should withdraw the ID result.
* Both direct writers call replace and can return a record array or nil.
  The ID writer does not return IDs. A synthetic rollback injected at
  replace_records yields nil for both sends. Their signatures require
  preserved record array bounds including callback effects. Scope,
  target and FK changes invalidate the corresponding evidence.

AssocMany.criterion is exact in the deliberately conservative model
which admits unexpected values when evidence is absent. The replay
uses SQLite tables and generated associations, omits application callbacks
and inverse discovery, and checks four combinations of the two evidence
flags. The richer projection needs both flags. All RBS files are parsed
and validated. No official measurements or rename authorization.

    a345e19a43d514884d6fbf9f165f032bd4c42502f5647cae964efc545d43f6f3  many.json
    30fcb96acb27895472cb5a2faaf6320299c04196f8946871d822b8bc3900e1a8  many_skips.json
    ac804e35e995ed13ab0112b0e3555bb66e6188fea50307b2d217db421bb89dc4  many_proxy.json
    813e1a7d8180cc7f23c466f5774b0e3bd70a067f997c5c35a0f213cb6b1b725d  collections.rbs
