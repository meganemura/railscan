# Template dependencies of withdrawn declarations

Run after render_paths.md with the Saturation module from alias_cross.md.

```sh
LEAN_PATH="$r/alias_scope:$r/rev4" ruby "$d/template_cut.rb" "$r/wbfacts.json" "$r/joined/certificate.json" "$r/rendercuts" "$r/template"
```

- template/cases.json e8c14b05b930932e2a4075299efd9a4ce408a57c61fd03a8be6233b4a5180e9b
- template/sites.json 3d39c847112f2bda77b6d2b427c78e101e1b9dc8c9ab2b4359d4b5ee192d38c7

Four compiled bodies failed top-level parsing due to yield. Wrap each
in a method for Prism. Of 100 entries, all 96 with code now parse.
Keep four missing entries in the denominator. Implicit and self calls
matching 34 helper names give 88 sites across 39 templates and 28 names.
Three sites lack a supplied host. These are possible dependencies.
Use 63 supplied render edges. The editing helper cut affects four direct
templates plus leafables/show through leaves/_header. Neither editor
alias has a direct match. No assertion about unseen or indirect calls.
TemplateCut.direct and parent establish propagation. Saturation.traceExact
checks least closure for the supplied graph. Withhold dependent claims
for review. No template or app slot is added by this analysis.
