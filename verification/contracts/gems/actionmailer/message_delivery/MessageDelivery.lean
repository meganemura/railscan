/- What a message delivery's deliver_now gives, for every application.

   deliver_now gives what the mailer's handle_exceptions gives: the
   value of its block, or, where an error is raised and a rescue_from
   handler takes it, what rescue_with_handler gives, which calls the
   handler, drops what it gives, and gives the error it handled (the one
   raised or one of its causes). The block gives what run_callbacks
   gives: false where a before callback halted, the environment's first
   value, nil, where an around callback never yielded, and otherwise
   what message.deliver gives. Mail::Message's deliver gives the message
   itself, and the NullMail that process leaves after an action that
   never called mail gives nil.

   So every delivery gives a Mail::Message, an error, false, or nil,
   whatever the handler gives: `gives_the_type`. Ruby decodes the
   observations of one run. -/
namespace Sigfactory.MessageDelivery

/-- The class of what deliver_now gives. -/
inductive Val where
  | mailMessage
  | error
  | falseValue
  | nilValue
  | other
  deriving DecidableEq

/-- How a delivery ends. A handled error carries what its handler gave. -/
inductive Ending where
  | mailed
  | rescued (handlerGave : Val)
  | halted
  | unyielded
  | silent

/-- What deliver_now gives on each ending: the handler's value is dropped
    for the error it took. -/
def gives : Ending → Val
  | .mailed => .mailMessage
  | .rescued _ => .error
  | .halted => .falseValue
  | .unyielded => .nilValue
  | .silent => .nilValue

/-- The values the type names. -/
def typed (v : Val) : Prop := v ≠ .other

theorem gives_the_type (e : Ending) : typed (gives e) := by
  cases e <;> simp [gives, typed]

/-- A handler that gives any value still leaves the error. -/
theorem the_handler_value_is_dropped (v : Val) : gives (.rescued v) = .error := rfl

/-- What the conformance saw: the class of what deliver_now gave on each
    ending, each one the type names. -/
def agrees (seen : List Val) : Bool :=
  !seen.isEmpty && seen.all (fun v => decide (v ≠ .other))

theorem agrees_sound (seen : List Val) (h : agrees seen = true) : ∀ v ∈ seen, typed v := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.MessageDelivery
