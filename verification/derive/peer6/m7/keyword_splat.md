# Keyword expansion and worker creation

After block_create.md, with fresh destinations

```sh
cp "$d/Containers.lean" "$r/set/"
sed '/^def main /,$d' "$d/DocumentArray.lean" > "$r/set/DocumentArrayCore.lean"
(cd "$r/set" && lean -o Containers.olean Containers.lean && LEAN_PATH=. lean -o DocumentArrayCore.olean DocumentArrayCore.lean)
ruby "$d/keyword_splat.rb" "$app" "$r/count" "$r/tempblock/partition.json" "$r/set" "$r/splat"
curl -fsSL https://rubygems.org/gems/concurrent-ruby-1.3.7.gem -o "$r/barrier.gem"
ruby "$d/thread_launch.rb" "$app" "$r/count" "$r/splat/partition.json" "$r/barrier.gem" "$r/set_launch"
ruby "$d/effective.rb" "$r/set_launch" "$r/set_launch/effective"
```

- splat/rows.json a2bf1daddb86a8cf4ef1a633bdb81498d5cb113ed9dc611e846533d93dca52f7
- splat/partition.json e5aca2a80678c85c1ba6b3afd51f87182d24e40a7f7b494f155ebcc8665d653f
- set_launch/rows.json 5c9aa67f1b5f1f5272875cbfc3add75d4d02a15b123e7ced537ea2ecda27b18e
- set_launch/partition.json 7bf2ba1c82c565da2c1d905fd7f7bb449e49ee60fc97227a529ed33d0a27c275

KeywordSplat.output composes DocumentArray.origin with exact record
keys, required and optional constructor inputs and normal allocation.
Require the normalization result contract, object guard, ordinary
symbol keys, no mutation between passes and stable dispatch. Assume
the pure normal-path model of both passes. Six mutations rejected.

ThreadLaunch.collected checks the positive native integer bound from
concurrent-ruby, the mandatory block and zero actual positional
arguments. The trace stores handles in reverse start order and assigns
fresh indices. Successful starts imply distinct handles and a count,
even if some blocks have already failed. No claims of liveness,
scheduling, join success, block results or database consistency.
Assume ordinary times/map, stable captured count, matching word size
and successful starts. Five mutations rejected. The rest argument
of Thread.new is unused. Conditional sites 130 → 131 → 133/140.
Authored slots unchanged, 613 definitions / 616 branches rechecked.
