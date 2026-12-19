# Attribute and constructor replay

Start at d196c09f phase1 on research/1524-public-api. Use Lean 4.36,
Ruby 3.4 and RBS 4.3.0. From the repository root run

```sh
d=verification/derive/peer6/m7
bash "$d/attribute_replay.sh" tmp/r91 tmp/r91/attr
ruby "$d/attribute_cut.rb" tmp/r91/attr tmp/r91/withdraw
```

The input directory contains the prior phase1 signature tree and ledger,
frozen wbfacts.json (b54a88c7), the pinned Rails tree at 439aad5a under
rails, peer rev4 Body.lean and compiled dependencies, and loofah-2.25.3.gem.
Use fresh output directories. The scripts check pinned data and read
verification/targets/writebook. They do not boot the application.

## What was checked

* history/sig contains 339 conditional additions among 349 distinct generated
  readers. Start with 161 database outputs and 161 raw reads. Add nine
  other getters per document column for three columns. The raw getter is
  already counted. Ten metadata methods stay open. The independent audit
  decodes all 349 with DefinitionBuilder and reverses edits in memory.
  All 841 files must then equal phase1 byte for byte.
* DbExit.normal proves preservation for arbitrary finite traces starting with
  a valid cache. DbExit.composed adds ordinary enum and JSON adapters.
  Nullable primitive serialization assumes the canonical cast domains,
  time conversion to Time or TimeWithZone and a still-valid mapping.
  Even a non-null schema column does not establish an initialized value.
* RawExit.serial connects persistence to the serialization result.
  RawExit.normal uses the per-field SQLite, form and writer profiles in
  raw.json. Both inclusions of the re-read union are checked. Numeric form
  input can still be a String before casting. In-place alias writes must
  respect these domains. Arbitrary writers invalidate this inference.
* DocumentHistory.normal covers change pairs and current, original and
  previous JSON trees. JSON keys must be strings, all nested writes must
  stay in the domain and temporal coercion must be disabled. It does not
  decide whether an attribute changed. Blob store metadata is open.
* ctor/tails.json records seven actual exit descriptions. InitRead.composed
  relates two URL writes to later readers on the peer model given stable
  fields. InitEmpty.atExit covers three assignments in one constructor.
  Four other cases use InitTail.sound with a normal prefix, ordinary dispatch,
  stable constants, standard array operations and the exception initializer
  returning self. Empty containers describe the instant of return only.
  All seven RBS results remain void. The method count stays 585 complete,
  24 partial and 4 unresolved, with 902/943 conditional slots.
* audit/attributes.json SHA256
  25ddc50dc25405dc3043e46879740d77f1f8242f80d710373b2aa8be7b41695c.
  The effective signatures of 613 definitions and 616 branches are unchanged.
  The three simulated cuts remove 104 clock, two enum and 20 document
  projections. The resulting 213/349 is local to this experiment.
  Downstream consumers outside this set require separate invalidation.

Prism, extraction, dispatch and alias coverage, RBS decoding and the
connection to Ruby and product execution remain assumptions. Whole.transport
requires independently sound expectations. This is a research projection.
Do not enable refactoring from it.

## Registration call site

After the above replay, use fresh output directories.

```sh
w=verification/targets/writebook
ruby "$d/compact_json.rb" "$w" tmp/r91/attr/history tmp/r91/compact
ruby "$d/effective.rb" tmp/r91/compact tmp/r91/ecompact
ruby "$d/register_path.rb" "$w" tmp/r91/compact tmp/r91/render
ruby "$d/register_cut.rb" tmp/r91/render tmp/r91/rendercuts
```

The alternative projection of slot 542 makes redirect_uris optional under
the JSON domain alone. The earlier registered projection remains separate.
At the render argument, a normally validated registration with unchanged
receiver state narrows it to a required nonempty array of at most ten
strings. RBS expresses Array[String] and Lean retains the length bounds.
The URI parser decision is opaque.

RegisterCut.transport requires independent evidence for other fields and
the dispatch to compact. It uses an explicit normal-return contract that
a validation failure on this path would require a swallowed rollback.
No evidence for the absence of rollback is manufactured from a normal return.
The 256 subsets give two required, 31 optional and 223 withheld outcomes.
These are synthetic profiles for one call site. No application slots are added.
The certificates are checked against pinned source shapes. They do not
prove the Rails callback chain, Ruby lowering or product correspondence.
