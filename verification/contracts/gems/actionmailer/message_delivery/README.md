# Message delivery

What a mailer call's delivery gives: `UserMailer.welcome(user).deliver_now` as a method's last line.

## What it writes

- `ActionMailer::MessageDelivery#deliver_now` gives `::Mail::Message | ::Exception | false | nil`: the message it delivered, the error a `rescue_from` handler took, `false` where a `before_deliver` callback halted, and `nil` where an `around_deliver` callback never yielded or the action never called `mail`.
- `deliver_later` stays out: it gives what the configurable `delivery_job` gives from `perform_later`.

## What the gem ships

The type is shipped (`gives`), closed over the methods its bodies call (`closed: true`): where a class of the app's checked code may answer one of them ahead after the boot, the type is withheld with the place.

- `deliver_now` runs `message.deliver` inside the processed mailer's `handle_exceptions` and `run_callbacks(:deliver)`, and gives what they give.
- `handle_exceptions` gives the block's value, or, where a handler takes the error, what `rescue_with_handler` gives: the error it handled, the one raised or one of its causes. The handler's own value is dropped.
- `run_callbacks` gives the block's value, `false` where a before callback halted, or the environment's first value, `nil`, where an around callback never yielded.
- `message` is `__getobj__`, the processed mailer's `message`, which the mailer mail contract types. `deliver_now` reads it through that reader (`through:`) and takes its writers, `process` and `message=`. `Mail::Message#deliver` gives the message itself, and the `NullMail` that `process` leaves after an action that never called `mail` answers `deliver` with `nil` from `method_missing`.

## What it stands on

- The marker lines of `stands_on` in the locked Action Mailer, Active Support, and Mail: the delivery in `deliver_now`, the message's reader and keeper, the processing, `handle_exceptions`, both `rescue_with_handler`s, the two values of `run_callbacks`, `NullMail#method_missing`, and `Mail::Message#deliver`.
- `message_delivery_conformance.rb` runs on the booted application. It makes mailers of its own and delivers an action that calls `mail`, an action that never calls it, a mailer whose `before_deliver` halts, one whose `around_deliver` never yields, and one whose handler takes an error raised before the delivery. It sees the message, `nil`, `false`, `nil`, and the error, with the handler's own value dropped, and that `deliver_now` is the method of the locked file. The contract writes only when the gems give the classes in `SEEN`.

## What it assumes

- The app does not hand a message delivery another message with `__setobj__`.

## What Lean proves

`MessageDelivery.lean` models how a delivery ends: mailed, rescued with any handler value, halted, unyielded, or silent.

- `gives_the_type`: every ending gives a value the type names.
- `the_handler_value_is_dropped`: a rescued delivery gives the error, whatever the handler gave.
- `agrees_sound`: the checker that `certify` asks about one run holds each class the conformance saw to the type.
