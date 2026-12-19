# Conditional recovery

    d=verification/derive/peer6/m7
    lean "$d/Recovery.lean"
    ruby "$d/recovery_replay.rb" tmp/r91/rec54
    ruby "$d/withdrawals.rb" tmp/r91/rec54/ledger.tsv prior tmp/r91/rec54/evidence.json

H10 covers one direct install with accurate fixed name bytes. Interpolation
and definition hooks must preserve other names. The synthetic title hook
changes an unrelated method before installation. H12 requires both arms,
including truthy cache hits and preservation through the store. The fixture
writes a string through an accessor before the integer fallback.

The TSV adapter retains every row and binds evidence to the full snapshot
and ordinal. Pass the original type column as argument two. Witness provenance
and normal execution are trusted inputs. The checker compares primitive
values against exact primitive unions only. Missing, stale, or unsupported
evidence cannot justify recovery. The four synthetic rows are not the
official ledger. No recovery or product integration is claimed.

For the isolated SimpleCov 1.3.2 control, extract the exact definition once
using the research Ruby outside the product bundle.

    ruby -e 'src=File.read(Dir[Gem::Specification.find_by_name("simplecov","1.3.2").full_gem_path+"/lib/**/coverage_accumulator.rb"].first); File.write("drop.src",src[/        def drop_incoming_tuples.*?^        end/m])'

From the checkout being tested, set d and src to absolute paths.

    SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest "$d/h13_replay.rb" "$src" held
    SIGFACTORY_CHECKER=steep bundle exec ruby -Itest "$d/h13_replay.rb" "$src" held

On 397a1404 replace the last held with hash for Steep only.
On fa6e2b63 both hold. Both keep the same invalid-send diagnostic with
inference off, on and rerun. These executable checks use raise, not
Minitest assertions. A fresh receiver in the isolated fixture returns
nil. The original gem lifecycle and the official ledger are separate.

    export LEAN_PATH=tmp/r91/rec54
    lean -o "$LEAN_PATH/Recovery.olean" "$d/Recovery.lean"
    ruby "$d/name_check.rb" "$LEAN_PATH"

Local syntax comparison across Active Support and Active Record 8.1.4.1,
SimpleCov 1.3.2 and parser 3.3.14.0. Only the first two gave sites.
For each successfully parsed source file compare the 23 interpolated
definition sites with distinct names in that file. Of 272 pairs, 265
cannot match the direct write under the fixed-end model and seven
remain possible. No ancestry, coverage or official recovery count.
The name criterion is exact for one arbitrary middle segment and
conservative for multiple holes. The fold theorem requires an inventory
covering all writes. In chars.rb:175 the literal table reverse/tidy_bytes
excludes slice! if membership holds at interpolation. A mutation can
invalidate that premise. The example checks the two spellings, not the
connection between source and yields.

h12_input.tsv is a normalized transcription from the Integrator's
1bb6751d-74d6-4294-b1b3-0dd482024777 on 1526 (1f0c526b versus its #40
revert). It is not the original TSV. All 37 entries retain distinct
identities and remain pending with an empty evidence map. This is an
adapter test, not the primary classification or a recovery count.

## Effects and cache writers

RecoveryEffects.lean states the two open premises as hypotheses.

    lean -o "$LEAN_PATH/Recovery.olean" "$d/Recovery.lean"
    lean "$d/RecoveryEffects.lean"

`maintainEffects` extends `maintain` to a step that runs Ruby code before
the install. The middle bytes may depend on the state after that code.
The target keeps `ok` when each step's code keeps it (`interpolation_effects`)
and each install whose fixed ends can produce the target writes an `ok`
value. `hookStep` shows the premise is needed: the name `ab` misses the
target `t`, yet the code that builds it writes 42 to `t`.

`writesKeepSlot` and `hitsFromSlot` give the `hits` hypothesis of
`memoUnion` from an inventory of every writer of the slot (`cache_hits`).
The last example shows the premise is needed: an outside writer stores a
string, and a truthy hit returns it although both arms name Integer.
Neither theorem says that an inventory is complete. That stays an input.

## Sorting the withheld gem rows

    ruby "$d/withheld_sort.rb" withheld_rows.tsv gem-sources > sorted.jsonl

The input is the ledger of gem methods typed before the soundness fixes and
untyped after, with the fix that withheld each row and any sigtap row that
contradicts the old type. The second argument holds unpacked gems named
`<gem>-<version>`. Each row that no run contradicted gets the premise the
proof lacks: `name_coverage` (H10), `cache_hits` or `union_member` (H12),
`hash_values` (C12b), `branch_coverage` (the rest).

For an H12 memo `@x ||= Const.new(...)` whose old type is `Const`, the
script lists every other store into `@x` in the gem: a write that is not a
nil or false reset, an `instance_variable_set` whose name is not a literal
of another variable, and an `attr_writer` or `attr_accessor`. The search
does not look at classes, so a write in an unrelated class counts. Where
none is left, `writesKeepSlot` holds inside the gem and the row names the
narrower premise `outside_writers`: no code outside the gem stores into the
variable. `Const.new` returning an instance of `Const` is a second premise
the script does not check. No row is marked recovered.

## Calls typed bot

`typedExitsBound` in RecoveryEffects.lean: when each statement the checker
typed as bot diverges (`honest_bot`), the typed exits and the last value
bound the result. The example shows a bot that returns, as `loop` does on
StopIteration, breaks the bound. `bot_calls.rb` counts the unproven H12
bodies whose only bot candidates are `raise` and `fail`: 652 of the 4,947
rows whose gem source was at hand. For those, `honest_bot` holds when the
checker's call record says the call reached Kernel#raise or Kernel#fail.

`honest_of_unshadowed` in Raising.lean discharges `honest_bot` for such a call. The checker reaches the core declaration, but at run time the first definition of the name along the lookup chain answers, and the program's definitions come in front of core's (a reopened Kernel, a prepended module, an extended object). With the L0 premise that core alone answers the name with a body that diverges, the call diverges whenever no program definition has the name, whatever the chain. The example shows a reopened Kernel answering in place of core. sigfactory's `Raising` applies the same condition to the checked texts.

## H10 names on the withheld rows

    ruby "$d/h10_names.rb" withheld_rows.tsv withheld_reason_full.tsv gem-sources

For each unproven H10 row the script reads the name argument at every site
the reason names and applies `possible` to the replaced method's name. On
the withheld ledger of main 397a140: 2,587 rows have sites that all miss,
3,874 have a site whose name has no fixed part or that the script cannot
read, 59 have a site whose fixed ends can spell the name, and 18 name no
site or no source. The 2,587 keep one premise, `interpolation_effects`.

## Layered derivation under hypotheses (Hypotheses.lean)

A derived type is a conditional theorem over its context Γ: its own hypotheses and those of every lower-layer lemma its derivation uses.
`layered` proves that a type is sound when every hypothesis in Γ holds, by induction on the layer; each local rule only says the node is sound given its hypotheses and its lemmas.
`gamma` computes Γ with fuel one past the node's layer, and `gamma_iff` proves it equal to the inductive Γ, so `discharge` states soundness on the computed context.
`withdrawExact` proves that refuting a list of hypotheses withdraws a type if and only if its Γ holds one of them, `kept` that every type left standing is sound when only the refuted hypotheses fail, and `monotone` that refuting more withdraws no fewer types.
`needed` is a one-node graph where the refuted hypothesis is withdrawn and the type is in fact unsound, so withdrawal is not over-cautious.
Axioms: `layered` and `needed` none; the rest `propext` and `Quot.sound`.
Compile: `lean Hypotheses.lean` (no imports).

## Shadow sites with computed names (Shadows.lean)

A site with a literal name can replace only that method; a site whose name the text does not spell (`send(name, ...)`, `method(:define_method).call`, `instance_method(:define_method).bind_call`, a prepended `Module.new` block) can replace any.
`kept` proves that a method the rule leaves typed (no computed-name site, no literal site of its name) keeps its definition through any run of the sites, in any order and any number of times.
`starNeeded` is the counterexample for a rule that counts literal sites only.
Axioms: `kept` uses `propext`, `starNeeded` none.

## Checked withdrawal of a layered ledger (LedgerCheck.lean)

The withdrawal a script proposes is checked, not trusted.
`rowOk` asks of one row only that it is withdrawn exactly when one of its own hypotheses is refuted or one of its deps is withdrawn.
`certified` proves that when every row passes, the proposal is exactly the set of rows whose context holds a refuted hypothesis, and `agrees` that it equals `Hypotheses.withdrawn`.
The executable builds the graph from the TSV, takes its Boolean layer check as the proof of `lower`, proposes the withdrawal in layer order, and checks every row.
On the layered ledger v0 (16,252 rows) it runs in under a second: refuting `core:::String#+` withdraws 149 rows, and `core:::Kernel#dup` with `hyp:rails/activerecord` withdraws 792, both certified and equal to gamma_check.rb.
