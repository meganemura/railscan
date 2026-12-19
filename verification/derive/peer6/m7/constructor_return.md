# Nominal contract for singular builds and creates

After constructor_set.md run with the pinned Active Record sources.

```sh
d=verification/derive/peer6/m7
r=tmp/r91
sed '/^def main /,$d' "$d/ConstructorSet.lean" > "$r/set/ConstructorSetCore.lean"
(cd "$r/set" && lean -o ConstructorSetCore.olean ConstructorSetCore.lean)
ruby "$d/constructor_return.rb" "$r/edSrc" "$r/wbfacts.json" "$r/sources/proofs.json" "$r/set" "$r/returns"
ruby "$d/constructor_mri.rb"
```

Expected contracts.json SHA256
9dda6ddfa8c64958a7b84f6426ab83e2ce205421a15ab007cb70b044c46a01dc.

107 public result class sets, 105 optional block argument classes,
321 damaged rows refused. ConstructorReturn.sound preserves the nominal
allocation class across arbitrary callback, save and installation
effects. The callback and final object agree by identity. Bang raises
on unsuccessful save in this model. Nonbang can return an unsaved
record. The two delegated methods need aligned role state and writer
identity because public_send invokes a setter directly. They do not
forward blocks. Assume ordinary allocation, supported attributes,
correct dispatch and normal local completion. The class predicate
is independent of mutable state. It says nothing about non-null
readers on unpersisted or modified instances. No argument type
improvement, new authored slot or product conclusion.

ConstructorReturn.expression includes nonlocal break payloads at
the expression boundary. required shows that even with perfect
ordinary returns, a bound on such payloads is necessary to reuse
the original type. A void callback result does not supply it.
The isolated SQLite control on Active Record 8.1.4.1 exercises both
association directions, invalid records and successful saves, an
escaping symbol on all six calls and delegated block omission.
This is not locked-version execution. Association methods match
by owner and name, never by name alone. For instance create_book
in the demo content class calls a private singleton method.
