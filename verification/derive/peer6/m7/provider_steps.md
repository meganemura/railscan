# Milestone M3: evidence for shared view lookup

Continue frame_inputs.md and constructor_origin.md. No target boot.

```sh
ruby "$d/provider_steps.rb" "$r/wbfacts.json" "$r/fdaudit/ledger.json" "$r/origins/rows.json" "$r/steps.json"
```

steps.json 8b0780a8fa8b97d6b3cb0b090d0a89f7fa1b92f07b847799200b3440965594a7

At fd208876 under lib/sigfactory, signatures.rb view_methods intersects
module lists and deduplicates names. view_lines supplies untyped returns.
reflect.rb views preserves some ancestor order but flattens helper_method
names. A unique visible name cannot yet justify transferring a result.

| evidence class | rows | conditional slots | denominator | next product step |
|---|---:|---:|---:|---|
| one visible provider |483|1108|1284| reflect.rb views record effective public owner, signature shape and origin per host, facts.rb persist it, signatures.rb project only agreeing and independently typed providers |
| external |718|870|1581| same lookup plus gem and API contract identity, check active contract and full signature including block before projection |
| controller |236|236|708| record generated wrapper and destination separately, require compatible delegation and state contracts |
| held |64|0|160| obtain input and configuration contracts first |

No lookup rule can prove application invariants, control hidden calls
or establish deployment stability by itself. Next measure how often
observed owners agree with candidate sets on controlled fixtures,
including an overriding ancestor omitted from the helper list.
Keep authored and interface counts separate.

Integrator reported LB composite A 519 → 539/1353 on fd208876, third
increment 475 → 509. Close the measurement hold on the four WB create
names. Keep them absent and retain all 117 constructor cells. The
archived flags are modeled. The LB aggregate does not check WB lookup
or classify the diagnostic delta.

```sh
ruby "$d/provider_probe.rb" "$r/s1main/lib"
lean "$d/ProviderProbe.lean"
```

A synthetic host calls the pinned Namespaces#views. Stub only app
classification and supply the host list. Ordinary lookup, an anonymous
public override, a private override and undef give identical view facts.
Actual public sends yield String, Integer, unavailable, unavailable.
This is a limitation on a proposed rule, not evidence of a current
wrong product output. ProviderProbe.collision rules out a positive
decision from the common projection alone. transfer assumes complete
host membership, stable effective definition identity (stronger than
owner equality), and the selected contract under the invocation state.
