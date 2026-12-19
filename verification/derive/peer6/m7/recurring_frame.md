# Conditional task results from config

After job_exit.md and traffic_range.md, unpack solid_queue 1.7.2 and
sitemap_generator 7.1.1 to tmp/r91 with gem unpack after checking each
archive against verification/targets/lobsters/Gemfile.lock. Then run

    d=verification/derive/peer6/m7
    ruby $d/recurring_frame.rb verification/targets/lobsters tmp/r91/jobclean1 tmp/r91/traffic3/full.rbs tmp/r91/solid_queue-1.7.2 tmp/r91/recurring

The outputs cover the 28 environment/task keys, counting repeated targets.
They concern the inner perform or command result on normal completion,
not enqueue receipts or scheduler return values. No commands evaluated.

* 9 class entries. Verify nil versus [nil] with the locked codec. Require
  standard absent-args defaults, no injected args, matching constant,
  stable callbacks, and an empty frame through all delivery steps.
  Read 7 zero-argument-compatible entries from the full projection and
  2 from the separate polymorphic projection. Only those two compose
  RecurringFrame.result with JobState.selective under its existing
  cleanup, SQL and system assumptions. Mastodon has no scheduled entry.
  Empty vectors give no rest-element evidence.
* 16 application commands. Read 15 singleton sends and one send after
  standard construction through private initialize. Require the pinned
  command grammar, constant lookup and the referenced contracts.
* 3 external commands. Two clear loops assume normal integer delete
  counts and no escaping StopIteration. One interpreter run assumes a
  fresh instance, normal config evaluation preserving membership and
  no diversion of control. The external theorems are conditional on
  these models. Source recognition and their mapping remain trusted.

Revoke on drift of config, lock, bodies, projection, call targets or effects.
This does not widen product coverage, verify arbitrary eval, or change
any of the 1143 authored slots.
