import JobLower
open JobLower
namespace JobPolarity

def source : Source Unit Nat where
  api := ⟨0,1,fun _ => False,fun _ v _ => v = 1,fun _ _ _ => False⟩
  effect := fun _ _ => True
  cond := fun _ c _ => c = true
  dispatch := fun _ _ _ => True
  cleanup := fun _ _ _ _ => True

theorem sameShape :
    lower (.returnIf .systemBang) = lower (.ifEnd .systemBang) := rfl

theorem different :
    Eval source (.returnIf .systemBang) () 0 () ∧
    Eval source (.ifEnd .systemBang) () 1 () ∧
    ¬ Eval source (.ifEnd .systemBang) () 0 () := by
  refine ⟨.early rfl,.take (u := ()) rfl (.system rfl),?_⟩
  intro h
  cases h with
  | fall no => cases no
  | take _ arm => cases arm with | system eq => cases eq
#print axioms different
end JobPolarity

namespace JobPolarity
def code : Body → List String
  | .raiseError => ["raise"]
  | .systemBang => ["system"]
  | .query => ["query"]
  | .returnUnless t => "unlessEarly" :: code t
  | .returnIf t => "early" :: code t
  | .ifEnd t => "tail" :: code t
  | .statement t => "step" :: code t
  | .send k t => "send" :: k :: code t

theorem injective {x y : Body} (h : code x = code y) : x = y := by
  induction x generalizing y <;> cases y <;> simp [code] at h ⊢ <;> grind
#print axioms injective
end JobPolarity
open JobPolarity

def main (args : List String) : IO Unit := do
  let a ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Recipe))
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List (String × List String)))
  let expected := a.map fun r => (r.owner,code r.body)
  unless a.length == 3 && expected == b do throw (IO.userError "control")
  let mut tests := 0
  for (_,xs) in b do
    for i in [:xs.length] do
      if ["tail","early","unlessEarly"].contains xs[i]! then
        for alt in ["tail","early","unlessEarly"] do
          if alt != xs[i]! then
            if expected.any (fun pair => pair.2 == xs.set i alt) then throw (IO.userError "control mutation")
            tests := tests+1
  IO.println tests
