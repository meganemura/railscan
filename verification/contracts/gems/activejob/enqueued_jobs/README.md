# Enqueued jobs

What a job's `perform_later` gives: `ReceiptJob.perform_later(order)`, `ReceiptJob.perform_later(order) { |job| ... }`, `ReceiptJob.new(order).enqueue`.

## What the gem ships

The types are the ones the gem ships (`gives`), for each job class the booted app holds (`jobs`, every named subclass of `ActiveJob::Base`):

- `perform_later` on the job class gives the job or `false`, and yields the job to a block.
- `enqueue` on a job gives the job or `false`.

`perform_later` takes the job it is given where the first argument is an instance of the class, and otherwise makes one with `new`. It yields the job to a block and gives what the job's `enqueue` gives. `enqueue` gives the job itself where the adapter took it (`successfully_enqueued?`), and `false` where it did not, as where a callback halted the enqueue, an `around_enqueue` callback did not yield, or the adapter raised an `EnqueueError`. Which adapter runs, and what it and the callbacks do, decides between the two and nothing else.

Where a premise does not hold, or the app holds another method under the name, the method is untyped, with the reason that `sigfactory untyped` lists.

## What it stands on

- The marker lines of `stands_on` in the locked Active Job: `Enqueuing::ClassMethods#perform_later` and `#job_or_instantiate`, and `Enqueuing#enqueue`.
- `enqueued_jobs_conformance.rb` runs without an application, on an adapter of its own. It calls `perform_later` with arguments, with a job of the class and of a subclass, with a job the adapter refuses, with a job whose `before_enqueue` halts and one whose `around_enqueue` does not yield, and with a block. It also calls `enqueue`. It compares the class of each value, and whether it is the job, with the ones the contract is written for, and checks which def answers each name.

## What it assumes

- A job class answers `perform_later`, and a job answers `enqueue`, with Active Job's own defs. The gem withholds the type where the app holds another.
- A job class's `new` gives an instance of that class, as `Class#new` does.

The contract has no Lean model: the type it gives is the job's class or `false`, which the conformance sees on each path of `enqueue`.
