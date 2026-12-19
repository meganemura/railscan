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
