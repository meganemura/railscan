# Renderer construction and repeated reads

After plain_new.md use the same variables and a fresh destination.

```sh
curl -fsSL https://rubygems.org/gems/redcarpet-3.6.0.gem -o "$r/redcarpet.gem"
cp "$d/Renderer.lean" "$r/set/"
(cd "$r/set" && lean -o Renderer.olean Renderer.lean)
ruby "$d/renderer_build.rb" "$app" "$r/external" "$r/plain/partition.json" "$r/redcarpet.gem" "$r/set" "$r/renderers"
ruby "$d/effective.rb" "$r/renderers" "$r/renderers/effective"
```

- rows.json 63405cc4b7fe30a153e6f5d78b6321e131977488d6654a7fee895df044e3bddc
- partition.json 2ff1f53d2ded08bd20f34446094acaeda004382a466441159f6592e67f91b4e0

Six sites in three chains. Infer two constant records from symbol-key
boolean literals. Replace the untyped HTML initializer and Markdown
factory with profiles for the observed shapes. Require the Ruby
subclass rest argument to accept a symbol-to-boolean hash. Check the
effective inner result's ancestry, the outer parameter type and the
declared destination. Fifteen mutations rejected. 112 → 118/140 sites,
613 definitions / 616 branches reread. Authored coverage 903/943.

RendererBuild.normal assumes object creation, ordinary option merge,
and successful wrapping by the native API. The locked extension
rc_markdown.c merges the hashes and requires a renderer base instance.
rc_render.c treats link_attributes separately as a map. Exclude it
from both boolean profiles. No verification of native code, rendering
behavior or sanitization. Require complete keys, no alias mutations,
ordinary dispatch and stable local flow. RBS records alone do not
rule out extra fields. The existing subclass signature admits more
arguments than this profile.

RendererBuild.selected strengthens the existing cell model with a
predicate on each selected object. RendererBuild.stable assumes a
truthy factory result and a stable cell for try and fallback.
RendererBuild.changed shows why two individually typed reads are
insufficient. A direct object followed by a factory leaves the
factory itself as the receiver of render. This is a model example,
not an observed write. Withdraw on changed constants, construction,
cell updates, API versions or dispatch.
