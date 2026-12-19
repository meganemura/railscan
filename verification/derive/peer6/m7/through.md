# Cache result versus escaping control

After traffic_range.md, run from the repo with the same dependencies

    d=verification/derive/peer6/m7
    o=tmp/r91/traffic3
    LEAN_PATH=$o ruby $d/through_db.rb verification/targets/lobsters tmp/r74/fix $o tmp/r91/loop4/full_nullable.rbs
    r=$PWD/tmp/r91
    export GEM_PATH="$r/kwtools:$(gem env gempath)" PATH="$r/kwtools/bin:$PATH"
    ruby $d/through.rb $o tmp/r91/through

Assume the pinned Keystore body, String key, stable dispatch, an optional
integer read and an ordinary callback receiving its Proc and producing
an admissible tag. Hits (including zero) bypass the callback. Misses return
the original callback value after successful put, even with intervening
writes. CacheThrough proves the least uniform tag bound for this relation.
Twelve isolated cases include a 0.5 miss then a 0 hit and two nil misses.
The observable result of a break can be a String without any write.

Six arms rendered by Lean and independently compared after parsing change
one declaration. No new app slots or uses in app/. On 18 synthetic calls
both checkers reject all 18 before, flag 11 after (warnings with bounded
generics, errors with overloads). On five additional integer contexts
both candidates lose all diagnostics including three necessary rejections.
ThroughControl proves exact Integer acceptance over an abstract hit and
miss semantics for direct next and break. A restricted Prism adapter checks
these five fixtures plus an unknown encoding. It cannot protect arbitrary
callers. Do not install this candidate, or chain it into other candidates.
The body-to-relation mapping, control targets, persistence, parser, RBS
encoding and real consumer behavior are outside the theorems.

Run lean on BreakOrigin.lean and ruby on break_origin.rb. Given unique
live dynamic target IDs and the correct origin for each escaping value,
transparent frames leave the destination unchanged. Only the matching
frame may merge the jump result with ordinary method results. Missing
targets provide no normal return evidence. Ruby probes include a stale
Proc, next, lambda, nested loop, empty receiver and multiple break values.
The source of IDs, bare nil and tuple packing, unwind overrides and Ruby
to event correspondence remain obligations. This lemma describes routing,
not extraction or a product fix.
