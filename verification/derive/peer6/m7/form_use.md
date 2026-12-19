# From form block bindings to field results

After helper_bind.md and the combinations run of view_yield.md:

```sh
d=verification/derive/peer6/m7
r=tmp/r91
sed '/^def main /,$d' "$d/HelperBind.lean" > "$r/bind/HelperBindCore.lean"
(cd "$r/bind" && LEAN_PATH="$PWD" lean -o HelperBindCore.olean HelperBindCore.lean)
ruby "$d/form_use.rb" "$r/wbfacts.json" "$r/cut/packets.json" "$r/combinations/7" "$r/bind" "$r/form"
```

Under form/ expect SHA256

```
c4a4797d7f372ef27e0f6e1eab171ebd9ee1662ba5778bf0ebfecd271bdfd82f  uses.json
569b2dfd184984c44963a087077bdd3ef6e6791d415b1304005b506fc01ffc6d  checked.json
1e0fcdbbbdd5d4493b2c6bd6ea2d6696b43a479bfe4147fbc636b80e84dbb118  sig/action_view/helpers/form_builder.rbs
```

20 named bindings, 46 direct sends within compiled code (96 of 100
templates have code). The 17 direct form_with blocks require standard
dispatch and default builder. Three forwarded blocks use HelperBind.chain
and the prior caller evidence. Reject explicit builder overrides, unknown
keyword splats and obvious shadowing or writes at these sites. The
forwarder itself accepts keyword rest so other callers may differ.
Offsets include the synthetic render_template header and count bytes.

FormUse.normal assumes entry, preservation of the receiver and effective
dispatch through argument evaluation, Rails field contracts for supported
inputs, and a separate app extension contract for markdown_area. The
run relation is for the selected invocation with its own input environment.
Normal returns only, allowing changed state. SafeBuffer is a String.
In particular button passes its captured value to button_tag. A custom
builder returning an object violates the premises. The theorem does not
establish these contracts, source correspondence, or reachability.

Ten framework return positions change from untyped to ::String.
Receiver lookup and return types are reread with RBS, including the
existing extension. No claim about the old loose parameter/block types.
The 613 authored definitions and 616 branches remain unchanged.
In packet order the first eight slices of 46 follow helper_cut masks
(0,0,0,0,46,46,46,46). Removing just forwarded lookup leaves 40,
removing direct entry leaves 6. The last 184 rows are negative controls.
These are site retractions, not universal API withdrawals. The RBS tree
is the full-premise research scenario only. Neither site counts nor
framework declarations increase the 903/943 authored slots.
