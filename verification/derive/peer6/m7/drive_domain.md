# Explicit option domains from guards

Continue context_replay.md on its bounded configuration branch.

```sh
ruby "$d/drive_domain.rb" "$r/context/final" "$r/views/api" "$r/drive"
ruby "$d/view_audit.rb" "$r/compact" "$r/drive" "$r/driveaudit"
ruby "$d/drive_read.rb" "$r/drive"
```

- drive/view.json c990d5b9aad4fbce64137afc6ed4812f6516b79291bd5cb783b458a8d96836fc
- driveaudit/all.json 98447034d354a191f881550ad00f59ebb403825725edb7d25ebe1c6fa805bfd3
- drive/guards.json 51e98316f9da7d5853aa27035eff2d6876f984b06093a27630969cca21ab3b8e
- drive/domains.json 91eb334cba91842ea46fba60541766c4a1d0ed0e42fa4fa156b38307c46a2471

In 15 interfaces, two optional positionals and two forwarded keywords
replace unknown inputs. The wrapper now has the following signature.

```rbs
def turbo_refreshes_with: (?method: (:replace | :morph), ?scroll: (:reset | :preserve)) ?{ (?) -> untyped } -> nil
```

DriveDomain.wrapper characterizes successful guard traversal under
symbol membership, admissible defaults and normal tag/provide steps.
Absence represents omission only. A bad default suppresses emission.
It does not prove that calls use supported options. The source is
digest-pinned. Extraction, provider selection, helper availability,
standard symbol comparison and normal API results are assumptions.
Withdraw all three projections if the shared provider changes.
An initial string comparison failed because the parser removes union
parentheses. Check canonical spelling and independently inspect the
effective AST for optionality, literal sets, position and result.
All 1501 branches pass the existing equality check. Shared interface
coverage 2109 → 2169/3733, full/partial/missing 630/807/64 → 675/762/64.
Exclude block internals as before. Authored coverage remains 903/943.
