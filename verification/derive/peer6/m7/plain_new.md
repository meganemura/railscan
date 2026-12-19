# Zero-argument construction and nested aliases

After scoped_create.md use fresh destinations, rails-html-sanitizer
1.7.2 and the locked Rails source.

```sh
curl -fsSL https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activesupport/lib/active_support/cache/memory_store.rb -o "$r/memory_store.rb"
ruby "$d/external_new.rb" "$r/press" "$app" "$r/memory_store.rb" "$r/external"
ruby "$d/plain_new.rb" "$app" "$r/external" "$r/choices/partition.json" "$r/plain"
ruby "$d/effective.rb" "$r/external" "$r/external/effective"
ruby -rrails-html-sanitizer -e 'c=Rails::Html::FullSanitizer;p [c.name,c.instance_method(:initialize).owner,c.instance_method(:initialize).parameters,c.method(:new).owner]'
```

- resolved.json 0c58dcb073aa204631f2c3bb8f545c1d9e7bb8492c2b821b80893615444b95df
- rows.json d0960bc119bd60b8f1df85c4d21c51ec7b91884aee9c827090b7993c4e8d1752
- partition.json 3df43f7e184a737e6177b2632194c79844accd3cc1a104bfcae3530ae3018b34

The first five sites resolve against the prior tree. Supply a minimal
MemoryStore zero-argument contract and replace two untyped constants
with module and class aliases. Normalizing the full name once failed
in RBS 4.3. Resolve Rails::Html to Rails::HTML before resolving the
nested FullSanitizer alias to Rails::HTML4::FullSanitizer. The resulting
new has BasicObject as its RBS origin, from inherited initialize.
In the isolated gem the initializer is BasicObject with no parameters
and new is inherited from Class. This observation does not establish
dispatch in a booted app. Require that lookup and result contract,
normal class allocation, stable class through initialization, lexical
resolution, ordinary Class#new and complete RBS arity decoding.
PlainNew.result discards the initializer value and proves membership
for every accepted return. Fourteen mutated entries refused. Withdraw
on alias drift, initialization changes or different call binding.
Sites 105 → 110 → 112/140. Effective replay 613/616. No authored gain.
