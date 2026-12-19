import Translation
import TextCore
open Body Terminal Translation TextExit
namespace PairText

theorem seqRun (w : World) (n) (a b : Expr) (s : State) :
    (eval w (n+1) (.node "seq" "" [a,b])).run s =
    match (eval w n a).run s with
    | (.ok _,t) => (eval w n b).run t
    | (.error e,t) => (.error e,t) := by
  rw [eval]
  generalize eval w n = f
  simp only [List.forIn_cons, List.forIn_nil, bind_assoc, pure_bind, Terminal.step]
  cases h : (f a).run s with
  | mk r t =>
    cases r <;> try rfl
    simp only
    cases (f b).run t with
    | mk z u => cases z <;> rfl
  simp

theorem assignment (safe : Stable a) : Stable (.node "let" k [a]) := by
  intro w n
  cases n with
  | zero => intro s v post h; cases h
  | succ n =>
    rw [eval]
    apply Terminal.bind (safe w n)
    intro x s v post h
    cases h

def shape : Expr → Bool
  | .node "seq" "" [.node "let" _ [a],.node "interp" k xs] =>
      extended 32 a && stableText 32 (.node "interp" k xs)
  | _ => false

theorem sound (valid : shape ir = true) (ok : Allows w n ir s (.normal v) post) :
    ∃ t, v = .str t := by
  unfold shape at valid
  split at valid
  · rename_i key a k xs
    simp only [Bool.and_eq_true] at valid
    obtain ⟨ha,hb⟩ := valid
    have h := ok.1
    cases n with
    | zero => cases h
    | succ n =>
      unfold run at h
      rw [seqRun] at h
      cases eq : (eval w n (.node "let" key [a])).run s with
      | mk z u =>
        rw [eq] at h
        cases z with
        | ok x => exact interp (stableTextSound 32 _ hb) (w:=w) (n:=n) (s:=u) (post:=post) ⟨h,by simp⟩
        | error e =>
          cases e <;> cases h
          exact False.elim (assignment (extendedSound 32 _ ha) w n s _ _ eq)
  · contradiction

theorem checked (same : full src ir = true) (valid : shape ir = true)
    (out : observe w n src s = (.normal v,post)) : ∃ t, v = .str t :=
  sound valid ((fullBridge w n src ir same s post _).mpr ⟨out,by simp⟩)
theorem signature (same : full src ir = true) (valid : shape ir = true)
    (tyOK : ty = "::String") (out : observe w n src s = (.normal v,post)) :
    ty = "::String" ∧ ∃ t, v = .str t := ⟨tyOK, checked same valid out⟩
#print axioms signature
#print axioms checked
end PairText

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let r ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := Translation.Input))
  IO.println (full r.src r.ir && PairText.shape r.ir && args[1]! == "::String")
