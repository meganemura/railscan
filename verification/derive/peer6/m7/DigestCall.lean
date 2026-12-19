import TextCore
import Translation
open Body Terminal TextExit
namespace DigestCall

theorem splitBind {α β : Type} {v : β} {m : M α} {k : α → M β}
    (ok : (m >>= k).run s = (.ok v,t)) :
    ∃ x u, m.run s = (.ok x,u) ∧ (k x).run u = (.ok v,t) := by
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _ at ok
  cases h : m.run s with
  | mk a u =>
    rw [h] at ok
    cases a with
    | error => cases ok
    | ok x => exact ⟨x,u,rfl,ok⟩

theorem arg {w : World} (safe : Stable (.node "interp" tag parts))
    (ok : (inputs w n r [.node "interp" tag parts]).run s = (.ok p,t)) :
    ∃ str, p.2 = [.str str] := by
  unfold inputs at ok
  rw [List.mapM_cons,List.mapM_nil] at ok
  obtain ⟨_,start,_,rest⟩ := splitBind ok
  obtain ⟨_,_,args,done⟩ := splitBind rest
  obtain ⟨v,u,h,args⟩ := splitBind args
  obtain ⟨str,rfl⟩ := interp safe (w:=w) (n:=n) (s:=start) (post:=u) (v:=v)
    ⟨by unfold run; rw [h], by simp⟩
  cases args
  cases done
  exact ⟨str,rfl⟩

theorem result {w : World}
    (hr : stableText 32 r = true)
    (ha : stableText 32 (.node "interp" tag parts) = true)
    (api : ∀ recv text heap y post, w.send k recv [.str text] heap = some (.ok y,post) →
      ∃ z, y = .str z)
    (ok : Allows w n (direct k r [.node "interp" tag parts]) s (.normal v) post) :
    ∃ z, v = .str z := by
  have eq := ok.1
  match n with
  | 0 | 1 => cases eq
  | fuel+2 =>
    rw [reduce,step] at eq
    cases hi : (inputs w fuel r [.node "interp" tag parts]).run s with
    | mk exit st =>
      rw [hi] at eq
      cases exit with
      | error e =>
        cases e with
        | ret val => exact False.elim (noReturn (stableTextSound _ _ hr)
            (by simp [stableTextSound _ _ ha]) fuel val st hi)
        | _ => cases eq
      | ok p =>
        obtain ⟨text,ht⟩ := arg (stableTextSound _ _ ha) hi
        change outcome ((finish (w.send k p.1 p.2 st.heap)).run st) = _ at eq
        rw [ht] at eq
        cases h : w.send k p.1 [.str text] st.heap with
        | none => rw [h] at eq; cases eq
        | some response =>
          rw [h] at eq
          obtain ⟨answer,heap⟩ := response
          cases answer with
          | error => cases eq
          | ok x =>
            change (Outcome.normal x,{st with heap := heap}) = (Outcome.normal v,post) at eq
            cases eq
            exact api _ _ _ _ _ h
#print axioms result
end DigestCall

namespace DigestCall
def sha := "6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca:"
def receiver : Expr := .node "constant" (sha ++ "691:705:Digest::SHA256:0")
  [.node "constant" (sha ++ "691:697:Digest:1") []]
def site := sha ++ "691:763:hexdigest:2"
def accepts : Expr → Bool
  | .node "seq" "" [.node "call" k [r,.node "interp" tag xs]] =>
    k == site && Translation.same r receiver && stableText 32 r &&
      stableText 32 (.node "interp" tag xs)
  | _ => false

theorem checked {w : World} (valid : accepts tree = true)
    (api : ∀ recv text heap y h, w.send site recv [.str text] heap = some (.ok y,h) →
      ∃ z, y = .str z)
    (ok : Allows w n tree s (.normal v) post) : ∃ z, v = .str z := by
  unfold accepts at valid
  split at valid
  · simp only [Bool.and_eq_true,beq_iff_eq] at valid
    rcases valid with ⟨⟨⟨hk,_⟩,hr⟩,ha⟩
    rw [hk] at ok
    exact result hr ha api ok
  · contradiction
#print axioms checked
end DigestCall

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let trees ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Body.Expr))
  IO.println (Lean.toJson (trees.map DigestCall.accepts)).compress
