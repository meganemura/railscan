# Single-argument Rails profiles and structural callback

After keyword_splat.md use fresh destinations.

```sh
base=https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7
mkdir "$r/api_inputs"
for part in logger parameter_filter message_verifier message_encryptor key_generator; do
  curl -fsSL "$base/activesupport/lib/active_support/$part.rb" -o "$r/api_inputs/$part.rb"
done
curl -fsSL "$base/activemodel/lib/active_model/naming.rb" -o "$r/api_inputs/naming.rb"
ruby "$d/single_profile.rb" "$app" "$r/set_launch" "$r/set_launch/partition.json" "$r/api_inputs" "$r/profiles"
ruby "$d/callback_tuple.rb" "$app" "$r/profiles" "$r/callback"
ruby "$d/effective.rb" "$r/callback" "$r/callback/effective"
```

- profiles/rows.json 461ce1c6652087fcbcdec48a734a5f77ec0695846ad69e7f227e6ed9139ce3bc
- profiles/partition.json 6b64a5da307583f21e47dd48fea80d265118bb177c5eeb0abfb824903a47ad83
- callback/rows.json 0aed8f6967c19a9acd88d1e6915f17be3646c446e61ffb390f0a41a30438099d
- callback/partition.json d07d96313ef40635d707b6cc7d0194046c8fce12ea45ad320e508c756eb03973

SingleProfile.normal checks actual atom inclusion and exact keyword
agreement under source, stability and constructor contracts. Require
ordinary concern installation on the three named classes, String
returns from the framework key generator, no local reassignment of
log after StringIO creation, and only string, symbol and regexp
filters including any framework defaults. No secrets are read.
The logger profile uses the logger standard library. Eighteen
mutations rejected.

The middleware in config is outside the authored inventory. Infer
a restricted entry for the test lambda with a captured string, a
two-field environment, an integer status, one mutable string header
and a string array body. Require ordinary app storage and callback
dispatch and a string replacement. CallbackTuple.result proves type
preservation for either modeled header branch. No decision about
which branch runs, arbitrary Rack apps, MIME policy or security.
Four mutations rejected. The environment and source mapping remain
external checks.

Conditional input sites 133 → 139 → 140/140 for the fixed new,
create and create! syntax inventory. This counts conditional input
profiles, including test and generated sites, independently of
reachability. No single-environment or global dispatch proof.
The original 613 authored methods / 616 branches reread, 903/943
slots unchanged. No product or rename eligibility follows.
