# Fixed-length splat replay

Run from the research checkout with the Ruby bundle active and an offline Rust dependency cache.

    bash verification/dispatch/actions/consumed_splat_replay.sh ../scarp tmp/new-output

Use a new output directory. This copies the compiler sources into the experiment directory. The input file digests pin Steep 2.1.0 and the Scarp send argument implementation from 9ade919138f600136f77a7bf6abaf41bda60c97b. It leaves both input installations unchanged. An optional REPLAY_CACHE must be an absolute path to a private disposable Cargo target directory. Each checker receives a paired change. This is research only and would require coordination before release because the change intentionally differs from unmodified Steep.

## Invariant

When a splat has a tuple of length n, consume n positional parameter types. The result of consumption already describes the entire expected tuple at that position. Applying Array again asks for an array of those tuples. Preserve the expectation returned by consumption. When checking a non-tuple splat against a uniform rest parameter, the expectation describes one element and still needs the array wrapper. In particular, the element itself can be a tuple, so testing only the shape of the expected type is insufficient.

The probe checks required and optional positions, a middle splat, reversed elements, overload selection, nested tuples, literal arrays and rest arguments. It checks exact return types for successful calls and rejects a missing call row. It does not prove general soundness for forwarded arguments, trailing keyword hashes, variable-length unions, repeated splats or unusual coercions.

## Application experiment

The separate callback experiment constrains a single read inside a deferred block, assuming the same test instance, a completed assignment from a standard two-key selection, string-or-nil values, stable method lookup, and no intervening mutation or alias write. An unset variable can splat to zero arguments. Mutation can produce an overlong array. Neither case is covered by the two-element assumption. Keep the conditional block replay separate from unconditional inference and from the inclusion host parameter.

## Zero arity

For exact nil at a positional splat, consume zero positions and advance
one syntax argument. Recheck the expression against nil, not an empty
tuple. A required parameter remains required. One nil element in an array
still consumes a position. This assumes ordinary nil splat semantics.
The private replay now checks 11 valid and 9 invalid calls per engine.

For the pinned host replay, regenerate the private synthesize file with
wb_callback_pair_scarp.rb on its original input and build with the generated
send_args.rs. Use the same host overlay in both engines. Run each twice,
with CALLBACK_PAIR=empty and CALLBACK_PAIR=pair respectively, without
TUPLE_EXPECTED. Supply the four call JSON paths after the source root:

    ruby "$d/wb_callback_join.rb" "$w" steep0 scarp0 steep2 scarp2

Keep each .branch receipt adjacent to its report. The Ruby engine omits the
argument shape from this export and its two reports may be byte-identical.
Its receipt records the type injected at the pinned read. The other engine
exports the splat input directly. These checks detect replay mixups, not
forged artifacts. The shared result is conditional on closure over both
shapes. A third write invalidates closure even if these replays still pass.
