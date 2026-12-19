# Block result after cleanup

After default_count.md use a fresh destination.

```sh
ruby "$d/block_create.rb" "$app" "$r/count" "$r/tempblock"
```

- rows.json 9423e15a08a228ae1a4afe8f39de10963575539897c20a1a23e40724610b10c8
- partition.json 905ba4fca9cc9ced47d74a28f8ca6095aaf6b2fc45071e9772eda4b691c9c698

Load the standard tempfile signatures. Both calls pass two string
components and binmode true. The keyword rest is untyped in RBS,
so require the explicit File.open binmode contract. Six direct callers
supply string extensions. Require ordinary dispatch and arguments,
normal block exit, no break, and cleanup preserving the result type.
BlockCreate.result transports such a predicate to the final state.
BlockCreate.notOpen shows that an open-handle predicate can fail
after cleanup, even when file class membership is unchanged. No proof
of the concrete foreign calls or assertion results inside the blocks.
Six mutations rejected. 128 → 130/140, no new authored slots.
