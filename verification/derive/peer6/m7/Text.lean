import More
open Body Terminal
namespace TextExit

theorem normalValue (safe : Stable e) (ok : Allows w n e s (.normal v) post) :
    (eval w n e).run s = (.ok v,post) := by
  have h := ok.1
  unfold Body.run at h
  cases he : (eval w n e).run s with
  | mk a t =>
    rw [he] at h
    cases a with
    | ok x => cases h; rfl
    | error e =>
      cases e <;> cases h
      exact False.elim (safe w n s v post he)

theorem bindText {α : Type} (m : M α) (f : α → M V)
    (good : ∀ a st, (f a).run st = (.ok v,post) → ∃ t, v = .str t)
    (ok : (m >>= f).run s = (.ok v,post)) : ∃ t, v = .str t := by
  rw [Terminal.step] at ok
  cases he : m.run s with
  | mk a t =>
    rw [he] at ok
    cases a with
    | ok x => exact good x t ok
    | error => cases ok

theorem interp (safe : Stable (.node "interp" k es))
    (ok : Allows w n (.node "interp" k es) s (.normal v) post) : ∃ t, v = .str t := by
  have h := normalValue safe ok
  cases n with
  | zero => cases h
  | succ n =>
    rw [eval] at h
    refine bindText _ _ ?_ h
    intro acc st eq
    cases eq
    exact ⟨_,rfl⟩
#print axioms interp

def stableText : Nat → Expr → Bool
  | 0, _ => false
  | n+1,e => if extended 128 e then true else
    match e with
    | .node "range" _ xs | .node "interp" _ xs => xs.all (stableText n)
    | .node "call" _ (x::xs) => stableText n x && xs.all (stableText n)
    | .node "seq" _ [x] => stableText n x
    | _ => false

theorem stableTextSound (n) : ∀ e, stableText n e = true → Stable e := by
  induction n with
  | zero => simp [stableText]
  | succ n ih =>
    intro e ok
    rw [stableText.eq_def] at ok
    dsimp only at ok
    split at ok
    · exact extendedSound 128 _ (by assumption)
    split at ok
    · rename_i k xs notOld
      intro w fuel
      cases fuel with
      | zero => intro s v post h; cases h
      | succ fuel =>
        rw [eval]
        apply Terminal.bind (many w fuel xs (fun x hx => ih x (List.all_eq_true.mp ok x hx)))
        exact fun _ => invokeClean _ _ _ _
    · exact interpStable _ _ (fun x hx => ih x (List.all_eq_true.mp ok x hx))
    · simp only [Bool.and_eq_true] at ok
      exact callStable _ _ _ (ih _ ok.1) (fun x hx => ih x (List.all_eq_true.mp ok.2 x hx))
    · intro w fuel
      cases fuel with
      | zero => intro s v post h; cases h
      | succ f => exact ih _ ok w f
    · contradiction

def accepted : Expr → Bool
  | .node "seq" "" [.node "str" _ []] => true
  | .node "seq" "" [.node "interp" k parts] => stableText 32 (.node "interp" k parts)
  | _ => false

theorem checked (typed : ty = "::String") (shape : accepted e = true)
    (ok : Allows w n e s (.normal v) post) : ty = "::String" ∧ ∃ t, v = .str t := by
  refine ⟨typed,?_⟩
  cases n with
  | zero => have h := ok.1; cases h
  | succ n =>
    unfold accepted at shape
    split at shape
    · cases n with
      | zero => have h := ok.1; cases h
      | succ n =>
        rename_i text
        have h := ok.1
        change (Outcome.normal (.str text),s) = (Outcome.normal v,post) at h
        cases h
        exact ⟨_,rfl⟩
    · exact interp (stableTextSound 32 _ shape) (n:=n) ok
    · contradiction
#print axioms checked

structure Entry where
  line : Nat
  expr : Expr
  ty : String
  deriving Lean.FromJson
end TextExit
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let entries ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List TextExit.Entry))
  let kept := entries.filter fun r => r.ty == "::String" && TextExit.accepted r.expr
  for _ in kept do
    let invalid := Body.Expr.node "seq" "" [.node "interp" "" [.node "return" "" [.node "nil" "" []]]]
    if TextExit.accepted invalid then throw (IO.userError "early return accepted")
  IO.println (Lean.toJson (kept.map (·.line))).compress
