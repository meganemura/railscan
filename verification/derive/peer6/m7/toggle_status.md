# Conditional toggle! status

Use the callback_tuple.md output and the pinned files from the first loop of
generated_status.sh. Use a fresh output. From repository root run

```sh
d=verification/derive/peer6/m7
ruby "$d/toggle_status.rb" tmp/r91/macroproof "$r/callback" "$r/toggle"
ruby "$d/effective.rb" "$r/toggle" "$r/toggle/effective" logger forwardable tempfile
sed '/^def main/,$d' "$d/GeneratedStatus.lean" > "$r/GeneratedStatusCore.lean"
lean -o "$r/GeneratedStatusCore.olean" "$r/GeneratedStatusCore.lean"
LEAN_PATH="$r" lean "$d/ToggleStatus.lean"
ruby "$d/toggle_mri.rb"
```

22 of 23 generated returns (19 classes, 3 interfaces) change from untyped
to bool? where save is bool?. Generic Persistence stays open. No argument
or authored slot gain. Rebuilt definitions, 154 negative certificate checks.
toggle.json e140b91294a815a4d800be5ca0bbb8fe129960dd0d15c46074c76a40ecd9c3b3
status.json f2504b6980c82da9d16fc95d6819551d80d449401d904901aec7374aaa6a95c1

Assume ordinary dispatch through the pinned tails including writer returning
control and standard save status semantics. Withdraw on overrides, changed
sources, save contract or effective lookup. Lean covers the projected status
trace only. Prism extraction, interface realizations and RBS decoding remain
trusted. MRI Rails 8.1.4.1 SQLite witnesses include absorbed rollback with
nil and changed memory despite unchanged persisted value. No state guarantee.
