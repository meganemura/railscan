# Conditional escape and field replay

These experiments write only temporary synthetic projects. They do not
change the product signatures or measure an application officially.
Use Ruby with Prism and RBS. From this directory run

    ruby normal_inputs_test.rb "$LB/app/mailboxes/inbox_mailbox.rb"
    ruby receiver_transform_test.rb "$LB/app/mailboxes/inbox_mailbox.rb"
    ruby normal_field_test.rb "$LB/app/mailboxes/inbox_mailbox.rb"
    ruby normal_callback_test.rb "$LB/app/mailboxes/inbox_mailbox.rb"
    ruby tuple_escape_test.rb "$LB/app/controllers/application_controller.rb"
    ruby tuple_field_join_test.rb "$LB"

Here LB names an optional research source snapshot. The Rails examples
normal_callback_live.rb and callback_witness_test.rb need the Shop gem
path including Active Support and Action Mailbox. They use no database.
The fixture assumes complete singleton dispatch, all host writes and
ordinary string conversions. Revoke on changed dispatch or boot, skipped
callbacks, conditional filters or intervening effects. A source-only
candidate does not establish those boot facts.

For the paired checker probes set P to this directory, and run from a
separate checkout of 48cb9fbf with the B228 hold from pd 1530 eaa29458.
Use a fresh output directory D. Run the first probe also from unmodified
48cb9fbf with prefix before instead of after.

    for c in scarp steep; do
      export SIGFACTORY_CHECKER=$c
      bundle exec ruby -Itest -Iverification "$P/break_transfer_live.rb" "$c" > "$D/after_$c"
      REPLAY=1 bundle exec ruby -Itest -Iverification "$P/break_transfer_live.rb" "$c" > "$D/replay_$c"
      REPLAY=1 CLIENT=1 bundle exec ruby -Itest -Iverification "$P/break_transfer_live.rb" "$c" > "$D/client_$c"
      bundle exec ruby -Itest -Iverification "$P/tuple_escape_live.rb" "$c" > "$D/escape_$c"
      bundle exec ruby -Itest -Iverification "$P/tuple_field_live.rb" "$c" > "$D/field_$c"
    done
    ruby "$P/break_recovery_test.rb" "$D"/{before,after}_scarp "$D"/{before,after}_steep
    ruby "$P/break_replay_test.rb" "$D"/replay_{scarp,steep}
    ruby "$P/break_client_test.rb" "$D"/client_{scarp,steep}
    ruby "$P/tuple_field_live_test.rb" "$D"/field_{scarp,steep}

Inspect the escape pair for the tuple-vs-array mismatch. The broad
array trial is a control only. The full escape replay likewise records
producer diagnostics even when every erroneous consumer is detected.
The field trial compares base, readers, fields with readers, consumers
alone and joint updates on identical input. It checks both valid uses
and a failing call under six deterministic MRI paths.

For local replacement checks use the B228 follow-up checkout a800a9af
and run replacement_join_live.rb under each checker as above. Its final
trial retains the partial-replacement diagnostic. Run the following in
the research directory, with C pointing to that checkout.

    ruby replacement_join_test.rb
    ruby guarded_fallback_test.rb "$LB"
    ruby fallback_guard_test.rb "$LB"
    ruby guard_transport_test.rb "$LB"
    ruby normal_tail_graph_test.rb "$LB"
    ruby memo_tail_dispatch_test.rb "$LB"
    ruby normal_tail_inventory.rb "$LB"
    ruby controller_origins_test.rb "$C/lib/sigfactory/contracts.json" "$LB"

Use the Shop gem path for fallback_guard_live.rb (in-memory SQLite)
and controller_render_live.rb (in-process Rack requests). Run
controller_origins_live.rb from C as above with the Shop gems available
and pass the two logs to controller_origins_compare.rb. The live trial
checks boot method chains. The source inventory instead hypothesizes
exact dispatch, including the absence of overrides, and the shipped
controller contract premises. Do not count it as a product delta.

Repeat the controller trial with NONLOCAL=1 in the live script and
comparator environments. This admits one guarded method exit followed
by an unconditional iterator escape. The original return is included
in the method result. Only the continuation sees the API result. A
return of external input still blocks the candidate. Run the two Shop
checkers serially if the temporary filesystem is low on inodes.

## Record reuse

Run record_reuse_test.rb, reuse_binding_test.rb and reuse_sources_test.rb
with LB as the first argument. The three views overlap. The first checks
eight possible wrapper methods, the second finds four model call sites
and two more under explicit block-self premises, and the third examines
an independent local association and a pre-action field context. Their
union gives candidates, not global method types. Association reflection,
ordinary dispatch and complete cache contents are necessary premises.

Run record_reuse_live.rb with the Shop gem path for SQLite witnesses.
Run reuse_shop.rb on the follow-up checkout just like controller_origins_live.rb
and pass the two logs to reuse_shop_compare.rb. It edits a temporary copy
of the generated signatures of the callers only. The exposed helper with
an arbitrary owner stays untyped. Each boot must identify the same
collection, and the signature change must not affect diagnostics.

### Conditional composition (Lobsters, source only)
From verification/inference, set LB to the local source snapshot and API
to the H10/B228 checkout lib/sigfactory/contracts.json. Ruby 3.4.8:

    ruby persistence_origins_test.rb "$API" "$LB"
    for name in tail_composition delivery_context incidental action_results model_writes model_action_reads; do
      ruby "${name}_test.rb" "$LB" "$API" || exit 1
    done
    ruby source_signatures.rb "$LB" "$API" > /tmp/conditional-signatures.jsonl

With the Shop gems and Ruby 4.0.9 run persistence_exit_live.rb,
delivery_context_live.rb and action_results_live.rb separately. A complete
signature here counts written formals and return only, excluding explicit
yield from completeness. It does not establish body typing, dispatch
closure, or the absence of implicit block use. Entries are fragments,
never checker input. Unindexed definitions retain their path and offset.
Recompute on any changed source, dispatch, API or callback assumption.
Local writes, callback reads and successful job delivery contexts have
different scopes and must never be added to signature counts.

### H10 and receiver-relative results

Use e40a1218 with Ruby 4.0.9, the Shop gem path and the research checkout
verification/inference directory as D. For each SIGFACTORY_CHECKER
(scarp, steep) export the variable and run the following in Bash. Set G
to the directory of installed Shop gems. These are isolated files in
temporary plain projects, never the official ledger.

    run_probe() { ruby -rbundler -Ilib:test "$D/$1.rb" "${@:2}"; }
    for toggle in 0 1; do
      FRESH=$toggle run_probe fresh_names_test
      FRESH=$toggle run_probe fresh_names_file "$G"/{websocket-driver-*/lib/websocket/driver/server.rb,rspec-rails-*/lib/rspec/rails/matchers/routing_matchers.rb,actionview-*/lib/action_view/helpers/date_helper.rb} > "$OUT/f$toggle"
    done
    ruby "$D/fresh_names_compare.rb" "$OUT/f0" "$OUT/f1"
    ruby -Ilib "$D/fresh_names_inventory.rb" "$G"
    run_probe receiver_result_test
    routes=("$G"/actionpack-8.1.4.1/lib/action_dispatch/routing/{route_set,mapper}.rb)
    ruby "$D/selector_replay_test.rb" "${routes[@]}"
    EXPORT_ROWS="$OUT/base" run_probe shadow_attribution "${routes[@]}" > "$OUT/observed"
    ASSUME_CLOSED=e3cb712c83b4dc260d0d49da4459a31d82135c4aea0d347f04dcee20f9e97410 EXPORT_ROWS="$OUT/experiment" run_probe shadow_attribution "${routes[@]}"
    ruby "$D/selector_delta.rb" "$OUT/base" "$OUT/experiment"
    run_probe shadow_attribution "$G"/activerecord-8.1.4.1/lib/{active_record/enum,active_record/relation/query_methods,arel/select_manager}.rb > "$OUT/record"

Use different OUT directories. Pass pairs of observed logs and then the
record logs to shadow_independence_test.rb. The closed selector assumption
is counterfactual: private helpers are accessible by send and the source
digest alone cannot justify closure. The selector experiment and body
proofs overlap. Never sum them or use them for dispatch or renaming.

### Source signatures and schema

LB is lobsters/lobsters 264d5897. Use its db/schema.rb, blob
0cef7039e8a31b854f2a4f96a19dd1b147853131, as SCHEMA. Use the same API
as in the earlier source composition. With Ruby 3.4.8 in D:

    ruby independent_signatures.rb "$LB" "$API"
    for name in schema_pairs map_receiver_chain yielded_contract; do
      ruby "${name}_test.rb" "$LB" "$API" "$SCHEMA" || exit 1
    done

With the Shop gems run map_receiver_live.rb and yielded_contract_live.rb.
The inferred conventional table names are hypotheses pending boot.
An arbitrary object can implement map to return itself. A block can use
break to bypass a post-yield return. These are scope restrictions, and
no known-context argument is emitted as a global parameter.

Run invoked_self_test.rb and, with the same Shop gem versions, run
invoked_self_live.rb with the record log from shadow_attribution.rb.
The sample resolves 23 definitions and executes two representative
calls. An overridden class name can conceal the generated relation
subclass; use Module#name bound to the real class. These are witnesses
for a bound method only. They do not license a later send or unknown
receiver. Never persist a lookup token across processes.
