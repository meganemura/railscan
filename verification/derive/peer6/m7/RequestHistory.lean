namespace RequestHistory

inductive Key where
  | alert | notice
  deriving DecidableEq
inductive Message where
  | absent | text (s : String) | other
inductive Event where
  | assign (key : Key) (value : Message)
  | expire (key : Key)
  | carry

def applyEvent (s : Key → Message) : Event → Key → Message
  | .assign k v, j => if k = j then v else s j
  | .expire k, j => if k = j then .absent else s j
  | .carry, j => s j

def Allowed : Key → Message → Prop
  | _, .absent | .alert, .text _ => True
  | _, _ => False

def Closed : Event → Prop
  | .assign k v => Allowed k v
  | _ => True

theorem normal {es : List Event} (closed : ∀ e ∈ es, Closed e)
    {s} (init : ∀ k, Allowed k (s k)) :
    ∀ k, Allowed k (es.foldl applyEvent s k) := by
  induction es generalizing s with
  | nil => exact init
  | cons e es ih =>
    refine ih (fun e h => closed e (List.mem_cons_of_mem _ h)) ?_
    intro k
    have h := closed e (by simp)
    cases e with
    | carry => exact init k
    | assign j v =>
      by_cases eq : j = k
      · subst j; simpa [applyEvent] using (show Allowed k v from h)
      · simpa [applyEvent,eq] using init k
    | expire j =>
      by_cases eq : j = k
      · subst j; cases k <;> simp [applyEvent,Allowed]
      · simpa [applyEvent,eq] using init k

example : ¬ Allowed .notice (applyEvent (fun _ => .absent)
    (.assign .notice (.text "external")) .notice) := by simp [Allowed,applyEvent]
#print axioms normal
end RequestHistory
