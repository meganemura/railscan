# Arguments at a forwarded view block

Start from json_frame.md. The second argument is the Rails source
tree at 439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7. Only the five
Action View helper files pinned at the end of view_yield.rb are needed.

```sh
d=verification/derive/peer6/m7
app=verification/targets/writebook
ruby "$d/view_yield.rb" "$app" tmp/r91/edSrc tmp/r91/poly tmp/r91/yields
ruby "$d/view_yield_mri.rb" "$app" tmp/r91/edSrc tmp/r91/yields
```

Expected SHA256

```
2da297d162d4cd79b76d50da61780cda58c76fbbeee8e761f1c8301b36524068  yields/links.json
28b355cf927482fe1577ee3e3e23976376fa209a9ea49da3b483d322eacf2338  yields/certificate.json
```

The authored ledger has 608 of 613 definitions with at least one
unknown block signature. This alternative resolves 11 argument vectors
(8 TagBuilder, 1 FormBuilder, 2 empty), plus 157 view copies. There
are 597 definitions left with an unknown vector. This separate measure
does not increase the 903/943 parameter and result count. No block
result was filled. The scripts check all 613 definitions and 616
branches and reject 168 argument mutations and 15 lost builder premises.

ViewYield.delivered states which arguments reach the original block and
checks the rendered method line. It assumes ordinary Rails dispatch and
the modeled capture rules. A tag supplies its builder. A block installed
by the wrapper on a label receives that builder but the nested explicit
capture of the caller block has no arguments. The button helper uses
content_tag, also without arguments. Form dispatch requires a standard
builder and no overriding options. Invalidate the form rows if either
condition disappears. Parsing, lexical binding, completeness of block
uses, Rails correspondence and downstream checker behavior remain open.

The synthetic MRI comparison loads pinned helper files and extracts
button_to, form_with and instantiate_builder with Prism. It uses a stub
buffer, builder and collaborators, stopping at the first caller yield.
It checks all 11 vectors plus a custom builder and a strict zero-arity
lambda rejected by tag dispatch. It proves neither successful return
nor safety for previously accepted callers. Do not promote to production.

## Combining the three profiles

Follow editor_options.md and markdown_path.md with the same poly
input, then run

```sh
ruby "$d/view_overlay.rb" tmp/r91/poly tmp/r91/editor tmp/r91/path tmp/r91/yields tmp/r91/combinations
```

choices.json SHA256 911ed17165fb969782e70027b28161817a75641021c4bf854848d15c63590e96
and 7/certificate.json SHA256
af64b9b6989591357a2cc1f49f3047266be4bec0ed4069e73f2a8c64d61ddd34.

Masks enable editor (1), page path (2), yield arguments (4).
The eight declaration deltas are 0,32,33,65,168,200,201,233.
Authored changes are 0,2,2,4,11,13,13,15. The same 943 slots remain.
Each selected row is checked against a common base. ViewOverlay.safe
transports an independently established predicate for a row in the
same world. Conflicting replacements fail. The changed authored
signatures are parsed from each resulting tree before the full
effective lookup comparison. The two route-specific profiles and the
block projection must have compatible premises. Successful merging
does not establish joint feasibility, actual caller coverage,
whole-program safety or resolution of every external type name.
The input roots are the pinned research trees. The script compares
line changes and certificate hashes, without attesting the filesystem.

## Template callers

```sh
ruby "$d/block_caller.rb" tmp/r91/wbfacts.json tmp/r91/yields tmp/r91/callers
```

calls.json SHA256 bc960432d3fc728588c4d49d01faeec0549ff8753b2d7eab2b35d041746fdd98.
Of 26 syntactic calls in compiled templates, 23 ignore the yielded
arguments and three bind one form builder. No support is claimed for
destructuring, nonlocal transfers or strict lambdas. Twenty-five calls
have owner/helper membership evidence. For the outstanding edit
partial, the compiled stream parent supplies both replace and append
branches. All four selected contexts (base and three routed classes)
include the helper. Dropping any one fails the context check.
This additional conditional edge assumes the stream renders in the
sending context, route inheritance, no other callers, and ordinary
lookup. Helper membership alone cannot prove dispatch identity.
