# Effective Rails view lookup through read-back

Follow host_evidence.md with the same LEAN_PATH. Use Rails 8.1.4.1,
Ruby 3.4.8 and RBS 4.3.0. This is a synthetic Rails fixture.

```sh
sed '/^def main/,$d' "$d/HostPool.lean" > "$r/host/HostPoolCore.lean"
lean -o "$r/host/HostPoolCore.olean" "$r/host/HostPoolCore.lean"
ruby "$d/view_literal.rb" "$r/literal"
(cd "$r/literal" && sha256sum * | sha256sum)
```

Digest of the output manifest
f5661fc4d1a66ea8c1ff03994394d5649ee33c23afe527c8b6915bb40d47d16e

Load a pinned helper into two ActionController classes and inspect
their actual view_context_class. Prism lowers zero-argument literals
and an instance-variable branch. Both alternatives contribute.
No authored RBS input. The first interface includes
`def label: () -> (::String | nil)`. A public override on one host
withdraws heading. A private override on the other also withdraws
active. Conditional declarations 4/4 → 3/4 → 2/4. The denominator
includes both withdrawn slots. For each stage parse RBS, check argument
shape and method names, then compare decoded return alternatives in
Lean. Removing nil, changing availability and reversing order all fail.
The 36 sample calls cover both flag values on both hosts.

ViewLiteral.sound proves inclusion for normal projected evaluations.
reread composes host coverage and tag membership given faithful decoding
and alignment of a successful method comparison with a projected run.
The latter requires complete host inventory, frozen bindings through
the call, no receiver-specific dispatch change, faithful Ruby lowering,
correct initial environment and no unmodeled state effects. Ruby
reflection, process-local id assignment, source checks and the RBS
parser remain trusted. Sample calls do not establish alignment.
No app measurement, product change or rename authorization.
