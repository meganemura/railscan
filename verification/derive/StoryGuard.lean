namespace StoryGuard
inductive Lookup where
  | missing | merged | live
deriving DecidableEq
inductive Response where
  | normal | raises
def error : Lookup → Option String
  | .missing => some "Can't find story"
  | .merged => some "Story has been merged"
  | .live => none

def reaches (s : Lookup) (response : Response) (explicitReturn : Bool) : Bool :=
  match error s with
  | none => true
  | some _ => match response with
    | .raises => false
    | .normal => !explicitReturn

theorem success_only (h : reaches s r true = true) : s = .live := by
  cases s <;> cases r <;> simp_all [reaches,error]

example : reaches .missing .normal false = true := rfl
end StoryGuard
#print axioms StoryGuard.success_only
