# Conditional normal returns in the shop

Use a disposable checkout of the verifier with both locked bundles installed,
shop under tmp/shopbundle. Run from repository root with Ruby 3.4.8. Set
BUNDLE_WITHOUT=scarp to select the measured Steep environment.

    bash verification/dispatch/derive/run.sh
    bash verification/dispatch/derive/run.sh callers
    WITHDRAW_FILE=vendor/tracking/tracking.rb bash verification/dispatch/derive/run.sh

The first line names the disposable fixture. Its changes.log names a directory
of changed RBS files and report.json. Overlay files are for research only.
The scripts use the tracked shop, remove its four own RBS files from sig,
enable types_from_bodies and create a private database. They do not boot
other apps. The review diff supplies the earlier shop chain conformance and
the solver from 1522. Use a fresh directory for every run.

The denominator is all 81 results.methods in this configuration, including
readers, test support and forwarded decisions. This is a measurement of the
body solver, not all definitions, calls or fields in a Rails app. Full means
the return and explicit formal parameters are typed. No parameter gains
are claimed. The 51 parameter entries include explicitly reflected block
slots. Implicit optional blocks in skeleton RBS do not count. Existing and
additional methods are counted separately. No type is added to the open
finder wrapper. Earlier measurements including handwritten signatures have
different denominators.

The conditional layer requires ordinary Ruby and Rails contracts, stable
boot bindings and load context, conventional constant resolution, unmodified
inputs to dispatch, no interfering callbacks or earlier effects, and the
same reviewed source bodies at runtime. The helper projection is limited to
the recorded mailer contexts. The test caller grammar assumes the recorded
chain and fresh literal arguments. Source recognizers are experimental.
A source hash is not evidence of closure. WITHDRAW_FILE simulates loss of
an explicit file dependency. Rebuild for framework, config, or scope changes.
Report rows retain the baseline reason even when a candidate was added.
Never feed these RBS files to rename or release tooling.
