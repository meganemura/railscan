# Separating form, builder and upload domains

After json_frame.md, from the repository root run

```sh
d=verification/derive/peer6/m7
app=verification/targets/writebook
ruby "$d/markdown_path.rb" "$app" tmp/r91 tmp/r91/life tmp/r91/poly tmp/r91/path
ruby "$d/markdown_mri.rb" "$app" tmp/r91/path
```

Expected SHA256

```
3c1e97d52c64f7d272c7672b2b85674d40c0a555114e6db555b58739b1066fd7  path/path.json
c4818adf4840d71dfcb5ae601c1c2b36f18ae45e0128da7c4d6282a9e15deb36  path/certificate.json
```

This path-specific alternative is a sibling of the editor experiment.
It changes 33 declarations and checks the 613 definitions and 616
branches again. No increase to 903/943. The builder method is outside
the authored ledger. Do not export path narrowing as a public contract.

* The new action writes @leafable. Given an initially absent @page
  and no other assignment, the template reads nil. No ordinary nil.leaf
  call completes. Leave slot 435 nullable. This is consistent with the
  earlier execution-path work on the three new and edit routes.
* On edit assume the page variable reflects the leaf target. Entry
  uses actual normal model yield and RoleState's closed trace. It
  excludes nil at 62 but permits Page, Section and Picture. The
  FormBuilder model must be unchanged and dispatch must forward
  exactly the page form's arguments. The name at 60 is :body.
* ForwardKeys proves value is absent. The reflection test then has to
  pass before the upload send because nil.content cannot return.
  pageOnly checks the eligible intersection against boot associations.
  This narrows 73 to Page. A value override or nil.content extension
  invalidates the conclusion. No converse or claim of normal completion.

The proof assumes matching route/template selection, ordinary model
and association dispatch, complete reflection rows, field identity,
no hidden writes and faithful call extraction. The return type uses
the prior API contract. The second script runs pinned helper code
with model, reflection and view doubles, stripping ERB output markers.
It checks nil stopping before yield, Section and Picture stopping
at content, Page reaching upload, and Picture reaching upload with an
override. This is a synthetic control, not a boot or a Rails proof.
