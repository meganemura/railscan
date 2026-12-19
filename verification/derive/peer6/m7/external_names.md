# Resolve third-party names and check nominal edges

After inner_send.md, including si.rb and noflash1, run from repo root:

```sh
d=verification/derive/peer6/m7
r=tmp/r91
curl -fsSL https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activesupport/lib/active_support/core_ext/string/output_safety.rb -o "$r/safe_buffer.rb"
bash "$d/validate_joint.sh" "$r" "$r/external3"
bash "$d/check_parents.sh" "$r" "$r/external3"
```

RBS 4.3.0, Ruby 3.4.8, locked minitest 6.0.6 and nokogiri 1.19.5
(x86_64-linux-gnu). The two Rails sources are pinned. Other parent
edges are read by reflection after requiring the locked gem versions
in a separate Ruby process. names.json includes hashes of actual
origin files including the native extension. The five class headers
and Minitest namespace are external premises. No app types are added.
api/external.rbs SHA256
4fb2f82883c03757eb317c5beae368440f34b7f749a1f51a6bb5893221e8b1d0.

With inquirer alone the three arms each had 48 diagnostics.
SafeBuffer and additional standard signatures exposed SocketError
and then OpenSSL::SSL::SSLError in the same union. With all inputs
the baseline, full projection and open history pass validate and
retain the 613 effective entries (616 branches, 14 _Record).
This says nothing about actual call arguments or application safety.

The control changes Attr's superclass from Node to String in a
separate directory. validate still succeeds. ExternalParents rejects
the edge mismatch and proves membership transport along any chain
of the five decoded edges assuming each recorded inclusion holds.
The RBS decoder, extraction of facts, gem environment, absence of
later replacements, and mapping of names to runtime values remain
assumptions. Regenerate on lock, source, platform or loader changes.
