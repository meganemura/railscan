# Default-valued counter

After relation_ids.md use a fresh destination.

```sh
ruby "$d/default_count.rb" "$app" "$r/ids" "$r/count"
ruby "$d/effective.rb" "$r/count" "$r/count/effective"
```

- rows.json a57d12427af159498bc8db7e6e280e20041c90884465fdff7186d12a02dd4d2e
- partition.json 1c0328aa57cffffb0c90a28d5b3cb476337ee8ee804e7614354992ae3040c57c

The zero default yields Integer, but it gives no key evidence.
All three receiver reads use the parameterized base key. Require
normal String parameterization, ordinary Hash equality and default,
unchanged keys, exact integer arithmetic, no other writes or escapes,
and ordinary interpolation. Replay @id_counts as Hash[String,Integer]
through the effective definition. Four changes rejected. Conditional
sites 127 → 128/140. One narrower field outside the 903/943 slots.
Effective replay 613/616.

DefaultCount.update and invariant cover arbitrary finite sequences
of modeled increments. DefaultCount.normal proves a positive next
count and characterizes when the original string is returned. It
does not prove global uniqueness. Inputs a, a, a-2 produce a collision.
The checked RBS key type depends on source and dispatch alignment.
The bare Hash type cannot express a non-nil default on missing keys.
