namespace BreakOrigin

inductive Frame where
  | pass
  | bind (id : Nat)
  deriving DecidableEq

def route (target : Nat) : List Frame → Option Nat
  | [] => none
  | .pass :: rest => route target rest
  | .bind id :: rest => if id = target then some id else route target rest

theorem resolved (target : Nat) (stack : List Frame) :
    route target stack = if Frame.bind target ∈ stack then some target else none := by
  induction stack with
  | nil => simp [route]
  | cons f fs ih =>
    cases f with
    | pass => simp [route,ih]
    | bind n =>
      by_cases h : n = target
      · subst n; simp [route]
      · simp [route,h,Ne.symm h,ih]

variable {V K : Type}
inductive Outcome (V : Type) where
  | normal (v : V)
  | escape (origin : Nat) (v : V)

def deliver (id : Nat) : Outcome V → Option V
  | .normal v => some v
  | .escape k v => if k = id then some v else none

def covered (has : V → K → Prop) (types : List K) (v : V) :=
  ∃ t ∈ types, has v t

def valid (has : V → K → Prop) (base : List K) (jumps : Nat → List K) :
    Outcome V → Prop
  | .normal v => covered has base v
  | .escape k v => covered has (jumps k) v

theorem merge {id : Nat} {has : V → K → Prop} {base : List K} {jumps : Nat → List K}
    (typed : valid has base jumps event) (caught : deliver id event = some v) :
    covered has (base ++ jumps id) v := by
  cases event with
  | normal w =>
    obtain ⟨k,h,hk⟩ := typed
    cases caught
    exact ⟨k,List.mem_append_left _ h,hk⟩
  | escape n w =>
    obtain ⟨k,h,hk⟩ := typed
    change (if n = id then some w else none) = some v at caught
    split at caught
    · subst n; cases caught; exact ⟨k,List.mem_append_right _ h,hk⟩
    · contradiction

#print axioms resolved
#print axioms merge
end BreakOrigin
