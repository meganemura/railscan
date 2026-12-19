# Control transfers into normal exits

After origin_read.md at this revision use exit_bounds.md and run

```sh
ruby "$d/exit_flow.rb" "$r/source" "$r/bounds.json" "$r/flow-exit.json"
```

- source/traces.json f32f65b971119cc09529c61dc3be09cca8278a50e5278679536822418aeea5de
- flow-exit.json 2ab2d54be5158885031e70b41e72ce81c0b8b4b7e59682cb9ddf78aeedc2cb4c

ExitFlow.normal proves inclusion for every reachable normal leave in
a projected instruction array. Permit transfers to any label with
arbitrary stack top, including optional entry points. Opaque operations
may set arbitrary values. Each direct return must follow a modeled
producer on the path. The marker itself cannot certify a value.
Use the same conditional contracts as exit_bounds.md only for terminal
sends. 32/34 pass. A new marker immediately before the first leave,
removing all contracts or inserting a leading leave fails in each of
34 bodies. The two separate branch adapters remain necessary.
This removes the direct-predecessor assumption in the abstract machine.
Assume faithful code extraction, all actual transfers represented by
the marker convention, no hidden exits, and valid contracts for each
terminal receiver and invocation state. No proof of MRI semantics.
