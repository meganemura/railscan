# Action Text input profile and capture

After json_frame.md, use a fresh destination for each script. The Rails
tree is at 439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7. The first input
needs actiontext/app/helpers/action_text/tag_helper.rb. The second
source directory needs actiontext/lib/action_text/editor.rb and
actiontext/lib/action_text/editor/trix_editor.rb at that same revision.

```sh
d=verification/derive/peer6/m7
ruby "$d/editor_options.rb" tmp/r91/rails tmp/r91/poly tmp/r91/editor
ruby "$d/editor_render.rb" tmp/r91/rails tmp/r91/edSrc tmp/r91/edMRI
```

Expected SHA256

```
ee2a038b08cec1bf6b59fdc598e7afbb241334cfffb2a5b3d0b668dd5b4dba2e  editor/dependencies.json
dac95929bc34146bed40ce6abf2d889f3f97ddd29b172f751d925cbc7798edaa  editor/certificate.json
f7b59ce8cef82c1b3e1085d60ef9efe40add99e143105a3d2b6c1363499b5413  edMRI/events.json
```

The alternative RBS limits the name to String, value to nullable
String and options to a record with optional name, value, class and
data. This is an admissible input profile with six candidate slots in
two names, replicated into 30 view declarations. DefinitionBuilder
checks all 32 and the existing whole pass checks 613 definitions and
616 branches. No closed caller evidence, so keep 903/943 unchanged.
The broader Rails form builder and custom value conversions need
additional contracts. A truthy boolean override breaks optional text.

EditorOptions checks normal preparation after symbolization, with
ordinary nil and string conversions, projected keys only, and string
route values. insert preserves a map of strings shared across a shallow
copy for each inserted key. It assumes a mutable data hash, standard
lookup and no hidden key collisions. EditorRender models Trix capture
before the two tag calls, under normal helper and concatenation contracts.
Drop these claims on editor, dispatch, config, conversion or API change.
Ruby lowering, completeness of projections, and RBS record semantics
remain outside the proof.

The 96 MRI cases use pinned helper and editor bodies, local ActiveSupport
and ActionView 8.1.4.1, and doubles for routes, editor selection, render,
capture and tag helpers. Eight captures, including both aliases.
This is an isolated comparison, not a locked app execution.
