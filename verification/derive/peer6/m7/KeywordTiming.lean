namespace KeywordTiming
inductive Conversion where
  | invalid
  | valid (entries : Nat)
inductive Outcome where
  | typeError | argumentError | returned
  deriving DecidableEq

def target : Conversion → Outcome
  | .invalid => .typeError
  | .valid 0 => .returned
  | .valid (_+1) => .argumentError

-- Conversion and wrapper entry may both affect the state.
def eager (convert : S → Conversion × S) (enter : S → S) (s : S) :=
  let (c,t) := convert s
  match c with
  | .invalid => (Outcome.typeError,t)
  | .valid n => (target (.valid n),enter t)

def deferred (convert : S → Conversion × S) (enter : S → S) (s : S) :=
  let (c,t) := convert (enter s)
  (target c,t)

theorem sameOutcome (convert : S → Conversion × S) (enter : S → S) (s : S)
    (stable : (convert (enter s)).1 = (convert s).1) :
    (eager convert enter s).1 = (deferred convert enter s).1 := by
  simp only [eager,deferred,stable]
  cases convert s with
  | mk c t => cases c <;> rfl

theorem sameState (convert : S → Conversion × S) (enter : S → S) (s : S)
    (stable : (convert (enter s)).1 = (convert s).1)
    (commute : (convert (enter s)).2 = enter (convert s).2)
    (skip : (convert s).1 = .invalid → enter (convert s).2 = (convert s).2) :
    eager convert enter s = deferred convert enter s := by
  simp only [eager,deferred,stable,commute]
  cases e : convert s with
  | mk c t =>
    cases c with
    | valid n => rfl
    | invalid => simp [e] at skip; simp [target,skip]

example : eager (fun s => (.invalid,s)) Nat.succ 0 ≠
          deferred (fun s => (.invalid,s)) Nat.succ 0 := by decide

def dependent (s : Nat) := (Conversion.valid s,s)
example : (eager dependent Nat.succ 0).1 ≠
          (deferred dependent Nat.succ 0).1 := by decide

#print axioms sameOutcome
#print axioms sameState
end KeywordTiming
