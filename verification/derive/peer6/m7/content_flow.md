# Template content keys and flow invariant

Continue drive_domain.md.

```sh
ruby "$d/content_flow.rb" "$app" "$r/drive" "$r/context/api" "$r/flow"
ruby "$d/view_audit.rb" "$r/compact" "$r/flow" "$r/flowaudit"
```

- flow/view.json f65a5fdc75c7b2039e10e485c646c0810fd333a20647dbb4424e16c49a675daa
- flow/sites.json 3ff23e6a78b6c2716e61e3ae39b339ba16090092e39584dbc8147ba232c0d781
- flow/keys.json 4f8e30101881554a0f388d59783b448318bd715dc66b888e0cba63c101b7066d
- flowaudit/all.json 4c68d17e4dc79c460aa79747b9102cf7eae29011b6bf944320325bf519746c0a

Standard ERB compilation followed by Prism failed on 24/32 matching
templates. Instead scan app Ruby and ERB (199 files), parse only
the direct tag expressions, close a trailing do with an empty body
and retain the left operand of a fallback. Record every matching line.
66 block captures and one read use footer, head, header, sidebar,
title or toolbar. Removing any single key fails coverage. Across 15
interfaces only the name slot changes. 2169 → 2184/3733, still
675 full, 762 partial and 64 missing. No authored gain.

ContentFlow.sound proves optional safe results and invariant preservation
for finite runs of the projected operations. An append abstracts the
entire new buffer. Assume valid initial state, standard flow behavior,
normal captures and well-typed effects by nested calls. The source scan
does not prove this simulation or exclude external calls. Keep this as
a restricted template profile. Recheck on source, provider or API change.
