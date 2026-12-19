# Scoped association creation

After struct_frame.md, from the repository root

```sh
ruby "$d/scoped_create.rb" "$app" "$r/wbfacts.json" "$r/structs" "$r/setup/partition.json" "$r/scoped"
ruby "$d/effective.rb" "$r/scoped" "$r/scoped/effective"
```

- rows.json cd8841d635c0d8bd41ab73849bb3d20fa5e091d58a3b3c263a4b121130c7156f
- partition.json ec45adebf8c1c9899e8876b12fc0c1fa79582b047d489ea152419fc7ad0ae326
- sig/edit.rbs ef54f6bc70355ac60219b3b2a23ce65bf45a479641a6e1aabb54763f4e5847df

The first replay refused an apparent owner mismatch. Inspecting
the effective declaration shows the association and reader originate
in Leaf::_Record. Require this exact interface. Resolve revision and
trash through the collection proxy and specialize only the relation
create! keyword to the nullable delegated union read from Leaf and
accepted by the Edit writer. No polymorphic build/create helpers added.
Both syntax sites now covered, 101 → 103/140. Twelve mutations rejected,
including dropping nil. Effective replay 613 definitions, 616 branches.
No increase to 903/943 authored slots.

ScopedCreate.normal requires the boot association and available scope,
ordinary scope dispatch, reader contract, relation stability across
argument evaluation and Rails single-record normal create! semantics.
It identifies the accepted writer atom and final Edit membership.
The trash call is also a method tail. The revision call has subsequent
effects and supplies no result theorem for its containing method.
No assertion of successful nil validation, scope feasibility, arbitrary
relation subclasses or AST alignment. Revoke on fact, type list,
dispatch, source or effective signature changes.

## Merge with two title keys

```sh
ruby "$d/press_record.rb" "$app" "$r/wbfacts.json" "$r/front101.gem" "$r/scoped" "$r/press"
ruby "$d/effective.rb" "$r/press" "$r/press/effective"
```

- rows.json 3d52c2ad41c6ab4ad73b370a3f4b60879cbfade970ff7f90bbae968f2685faf9
- callers.json 5af890f29e1830bb298d53b174dc773d16eab33ab4b0fb5062d8a2061c559a42
- partition.json 38431c819e17169fb14a2ac6172ff3dd563caa544155e38fb2f4d59dec69f942
- sig/leaf.rbs 4edb48e76cb8d130db2507d52ec9ce792ef91f16466f55dd8162d24d288fd3b6

A symbol default can coexist with a string form key. Retain both
in a dedicated positional record overload on the association proxy.
Under the ordinary hash and Rails assignment premises, either title
is a String. The caller scan finds 16 string literals, two document
calls over 14 parsed titles, one form call. Require a string default,
optional form text, no other keys, a declared leafable instance,
the boot association and ordinary single-record create! dispatch.
PressRecord.normal links input inclusion to the tail result for
this restricted profile. The broad Hash in press does not imply
that profile. A nil title passes the broad value union and fails
the profile. No global claim for other callers, hash coercions,
overload selection or normalization order. Four mutations rejected.
Conditional sites 103 → 104/140. Effective replay 613/616 unchanged.

## Constructor selected by a view argument

```sh
ruby "$d/class_choice.rb" "$app" "$r/wbfacts.json" "$r/press" "$r/choices"
```

- rows.json d8691a3c92916b17dca4357c3701e7e4bfcfe2b5d6c1c367fb6e3b3e7febf8ab
- partition.json 9b34e76e78592b1d0667fd940c8ceab62b5c5eaa450add78b9bc01e5eab15b32

The same kind.new site can select Page, Picture or Section. Match
three ERB constants to compiled calls and the singleton union. Require
each receiver to have at least one applicable zero-argument overload.
ClassChoice.total checks every such result and ClassChoice.normal
projects class and unsaved membership given the overload contract.
Drop one receiver, remove its branches or add a nil result for each
of the three. All nine rejected. One call site 104 → 105/140. Assume
ordinary constants and class dispatch, scoped helper binding and the
RBS arity decoder. No claim about URL helpers, other direct calls
or persistence of unsaved membership after subsequent effects.
