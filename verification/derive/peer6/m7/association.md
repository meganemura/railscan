# Singular associations
After dirty.md run `bash verification/derive/peer6/m7/association.sh tmp/r91/bypass16`.
The fixed 136-source manifest contains 70 direct belongs_to sends under
the selected ApplicationRecord class shape. Initial projection 5ea8fbe1
admits 60. With touch and counter cache effects allowed under invariant
preservation, implicit id and per-method override exclusion, 66 qualify.
Four polymorphic targets stay out. Topic#headline is overridden and
excluded separately. This yields 461 generated methods across 30 hosts
in addition to 156 prior members. No addition to the 1143 slots.

Assume default inflection, classes, FK mapping, generated ownership, no
untracked cache corruption and normal Active Record 8.1.4.1 dispatch.
A record denotes an instance of the resolved target including subclasses.
Constructors are restricted to zero arguments, no block. A nullable setter
returns its argument. Reset returns false specifically under this version's
belongs-to reset contract. Revoke on API drift. The cache abstraction
collapses unloaded and absent, allowing reload on a cache miss. Both
validation failure and transaction callbacks must preserve nominal types
on successful returns. The Lean trace is single-association only.

SQLite replay reconstructs associations with optional validation and
inverse discovery disabled, preserving target, key, touch and counter
options. It does not exercise real callbacks, scopes, app overrides,
joined transactions or prove extraction and RBS parsing. Shells supply
target names only. Recompute after source, schema or dispatch changes.

## Current versus previous change
A further 132 declarations cover association dirty checks. Reconcile
Comment#hat_previously_changed? with the identical prior declaration by
RBS owner, kind, name and full overloads. The resulting 748 unique
conditional application members plus two auxiliary members validate.
No equivalence between an association and an ordinary column predicate
is assumed. All 66 isolated new instances return nil for the current
predicate with no key or target, true after build, and false for the
previous predicate initially. The model allows nil from safe navigation
on the target. It assumes ordinary boolean new_record? and FK tracking.
No prediction of the exact dirty flag from a cache value is claimed.

    34c8bad5e4c98d82d3d82d2e88f092769450372ad3ef5c2f8b55d248bc1b3737  assoc.json
    7097df7d93230be48d3f369d558455b419f80bcb979c284f0c097e0853474c07  assoc_skipped.json
    da1891e34c933330fc6663c43a15d0b32139ae8def3e065b3800116c0ae5b5cd  related.rbs

## Local withdrawal and cross-association effects
The script reparses 593 loss files, one for every generated candidate
before overlap reconciliation. The two membership theorems concern
the local projection only. An actual override may invalidate other API
contracts or affect both sources of a duplicate. Recheck those separately.
Association.compose proves a normal trace bound across slots with fixed
resolved target types. Every additional changed slot requires renewed
nullable evidence. The theorem does not infer complete mutation sets.

## Polymorphic associations
After association.sh run `bash verification/derive/peer6/m7/poly.sh tmp/r91/bypass16`.
The four deferred macros have literal polymorphic: true, integer ID and
string type columns. No target class list is assumed. In this version,
the current predicate falls back to the boolean type-column check on
false or nil. Short circuit alone cannot convert a truthy nonboolean
into a boolean. Poly.current therefore uses the earlier nullable boolean
bound. Previous changes use a boolean first operand. Reset inherits the
same version-bound false contract. Drop the group on key, tag or owner
mismatch. Exclude target getters, setters and reload from this projection.
The 12 additional members bring the total to 760 plus two auxiliary.
This covers at least one operation for all 70 declarations, not every
operation. Replay tests new, tag-only mutation and saved states with
validation disabled and synthetic columns. It exercises no production DB.

    f70e137b5c523279eec7161b430703e41d8b6e273fda29421cf58f8aa0f913a0  poly.json
    22ab923be595649f022fc3b17a3d32c4b95d07d660924330282cea25ea42615a  poly_all.rbs

## Polymorphic cache projection
The same poly.sh also emits poly_cache.rbs (772 conditional members plus
two auxiliary). The common bound is ActiveRecord::Base or nil. A successful
setter preserves its argument, including nil. A successful reload requires
the loader bound alone. An ordinary read may use either cached or fetched
data and requires both. These are conditional API and dispatch premises.
All eight evidence combinations are independently parsed. The complete
projection includes 39 top-level model edges and ApplicationRecord's base
edge, reconstructed from pinned source and checked after parsing.
Do not interpret these shells as complete boot or inheritance evidence.

In all four isolated associations User, Story and Comment can be assigned,
read back and reloaded. In particular a save-time reference_type inclusion
validation is insufficient evidence to restrict transient assignments to
Comment and Story. This probe uses generated methods on synthetic classes.
It does not execute validations from the app. PolyCache.necessary shows
that every admissible cached value must fit any proposed common read type.
A narrower nominal union requires independent cache and load restrictions.

    2d893979144b2de37437ff577d4bad805183a0c8bad43e690ad7a756514619f8  parents.json
    6703dbcf61c6aee594c6b34cc855add75ef1757223209418ad667a78b6a7ca91  poly_cache.rbs

## Lean decoder for the pre-merge association file
association.sh additionally reads assoc.rbs in Lean. AssocCheck.every
proves that a matched action yields a value in the decoded type and
preserves the cache invariant. AssocCheck.complete covers every available
action of an accepted group. The checker validates class headers and
exact exhaustion, then rejects each single deletion, replacement with
untyped and change to a different boolean signature (1779 edits).
The decoder shares the name mapping with the emitter. The independent
Ruby check covers those names. This executable file replay differs from
the kernel witness for the eight handwritten bodies in assoc_chain.md.
