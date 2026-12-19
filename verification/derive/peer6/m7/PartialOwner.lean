namespace PartialOwner

def closed (roots available : List String) :=
  !roots.isEmpty && roots.all (· ∈ available)

-- Both stream actions render the same partial in the sending context.
inductive Render (roots : List String) : Bool → String → String → Prop where
  | replace : c ∈ roots → Render roots true c c
  | append : c ∈ roots → Render roots false c c

theorem inherited {roots available flag sender receiver}
    (ok : closed roots available = true)
    (run : Render roots flag sender receiver) : receiver ∈ available := by
  simp only [closed,Bool.and_eq_true,List.all_eq_true,decide_eq_true_eq] at ok
  cases run with
  | replace h | append h => exact ok.2 _ h
#print axioms inherited
end PartialOwner
