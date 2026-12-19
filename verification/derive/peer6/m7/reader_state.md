# Conditional reader state after association construction

After constructor_return.md use

```sh
d=verification/derive/peer6/m7
r=tmp/r91
sed '/^def main /,$d' "$d/ConstructorReturn.lean" > "$r/set/ConstructorReturnCore.lean"
(cd "$r/set" && LEAN_PATH="$PWD" lean -o ConstructorReturnCore.olean ConstructorReturnCore.lean)
ruby "$d/reader_state.rb" "$r/set" "$r/returns/contracts.json" "$r/readers"
ruby "$d/constructor_mri.rb"
```

Expected readers/edges.json SHA256
b53a3a6154d1a924ce7c6cedf9cb18422687016d85bac0e250904dced2970f41.

107 constructors lead to 12 possible classes. Compare 72 effective
public readers with the corresponding nullable _Unsaved method. For
each constructor use only names available across its entire result
domain. 738 constructor and reader pairs, 2976 mutations rejected.
These are possible projections, not observed call counts or gains in
the authored ledger. Existing signatures are not edited.

ReaderState.joined composes nominal construction and exact domain
coverage with a field trace. Assume the initial reader value has
its base type or is nil, with ordinary reader identity and valid
typed writes. This needs independent evidence from the application.
Unknown writes outside that domain revoke the whole certificate.
Within that domain a successful non-nil observation or typed non-nil
write permits narrowing until invalidation. A callback or a write
through an alias may remove that fact. A save alone is insufficient.
The SQLite control shows a genuine saved row whose in-memory value
has been cleared in after_save, then an alias write after reload.

Optionality is a conservative state projection. This does not prove
the class declaration, RBS intersection lookup semantics, eligibility
to assume non-null after persistence, or a safety condition for rename.
The checker relies on correct RBS parsing, AST type serialization,
lookup and binding the reader to the right object.
