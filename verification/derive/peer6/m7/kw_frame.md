# Keyword rest without overloads

Follow kw_branch.md and retain its output. Run

    bash verification/derive/peer6/m7/kw_frame.sh tmp/r91 tmp/r91/kwbranch5 tmp/r91/kwbranch7

The aggregate requires the same external library declarations.
Use the archived Scarp 0.1.0 and Steep 2.1.0. This isolated sample
does not represent current product checkers. Results compare diagnostic
line and severity, without proving dispatch, message or blame equality.

The 65 synthetic calls use five generated signatures on a sample class
with nominal shells. Each checker found these diagnostic counts.

| Projection | Diagnostics |
| --- | ---: |
| Open baseline | 11 |
| No-rest first then open | 15 |
| No-rest alone | 49 |
| Open then no-rest | 11 |
| Generic on all five | 12 |
| Generic only without explicit keyword parameters | 11 |

Both overload orders change five non-String block results from warning
to error. The narrow-first order also adds four warnings for empty
keyword splats. Making all five generic rejects a Hash[Symbol,Integer]
splat at the upload helper with optional String title. The modified
projection leaves this declaration unchanged. Only this projection
reproduced every baseline diagnostic position and severity among the
five alternatives. Keep the earlier overload experiment separate.

KwFrame.merged bounds right-biased writes by the union of the default
value type and K. A false data override defeats preservation of a
fixed data payload. KwFrame.generic assumes that the final renderer
accepts the resulting domain for normal returns, including block
behavior. It cannot establish that API premise or rendering success.
Abstract keys require stable identity without coercion or callbacks.
The Lean spelling check uses the pinned title marker as a snapshot
cross-check. Ruby separately checks the parsed keyword parameter lists.
Withdraw on parameter drift, changed binding or renderer contract.

Four authored rows (54, 216, 428, 431) and their projections yield
66 generic entries with 18 controls. For example the button becomes
`[K] (::String action, **K options) ?{ (::ActionView::Helpers::TagHelper::TagBuilder) -> ::String } -> ::String`.
K carries no concrete value-class information. Keep 903/943 and do
not promote the specialization to production or use it for renaming.

## Scarp 0.3.2 call detail

Run this isolated consumer comparison on the preceding signatures. Install
the Linux x86_64 gem locally (SHA256
ea592b5e07c44d9e23cd7a29074d0a41802e8cbe667ffc5c945271eab195072e,
RBS 4.2.0 dependency already available).

    r=$PWD/tmp/r91
    d=verification/derive/peer6/m7
    export GEM_PATH="$r/kwtools:$(gem env gempath)" GEM_HOME="$r/kwtools"
    gem install --local --no-document "$r/scarp-0.3.2-x86_64-linux-gnu.gem"
    export PATH="$r/kwtools/bin:$PATH"
    ruby "$d/kw_consumers.rb" "$r/kwbranch5" "$r/kw032" "$r/kwbranch7"
    ruby "$d/kw_calls.rb" "$r/kw032"

compare.json retains f1ef56f570a86a19254d9bc6176bf240a7f04c1016fd67f5e8b8e6009bd6befa.
sends.json has 0028aef74cceb8530542918d6c31ba5a140e2444895cf1ce8ab7d6de7a6d0fd1.
All 65 Sample receiver records agree for split including 54 typed and
11 error rows. Both overload orders replace nine String and two SafeBuffer
recovery types on error rows with untyped. Do not infer successful execution
or a normal return type from recovery. The checker identifies synthetic
Sample declarations only. No application call or rename measurement.

    lean --run "$d/KwEvidence.lean" "$r/kw032/sends.json" "$r/kwbranch7/kw.json"

KwEvidence.origin requires one matching declaration and typed status.
KwEvidence.recovery discards error rows regardless of their fallback.
KwEvidence.preserved transfers an eligible pair through the aligned
comparison. The driver checks line order and compares each eligible
result with every decoded signature of that name in the fixed projection.
This suffix test is limited to the two nominal outputs above. The
projection alone cannot establish diagnostic equality, full record
equality or implementation semantics. Keep both independent comparisons.

    ruby verification/derive/peer6/m7/kw_forward_probe.rb

The four pinned method bodies execute in a synthetic receiver with
route and tag doubles. Each baseline forwards a data Hash. All twenty
override probes preserve the supplied value by identity, including
nil and false. The String key "data" remains distinct from the Symbol
key :data at the sink. Model keys must include this distinction.
The probe ends before renderer conversion or block execution.
