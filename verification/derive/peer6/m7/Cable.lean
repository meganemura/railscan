import Translation
import Init.Data.String.Lemmas.Pattern.TakeDrop.String
import Body
import Terminal
open Body
namespace Cable

def selfCall (k : String) :=
  Expr.node "call" k [.node "self" "" []]

def setter (k f : String) :=
  Expr.node "seq" "" [.node "setter" k [.node "self" "" [],selfCall f]]

def lookup (key k getUser reject : String) :=
  Expr.node "seq" "" [.node "if" "" [
    .node "let" key [selfCall k],
    .node "seq" "" [.node "call" getUser [.node "get" key []]],
    .node "seq" "" [selfCall reject]]]

theorem hit (s : State) : (finish (some (.ok x,h))).run s = (.ok x,{s with heap:=h}) := rfl

theorem assign {P : V → Map → Prop}
    (rhs : ∀ x h, w.send f w.self [] s.heap = some (.ok x,h) → P x h)
    (frame : ∀ x h y t, P x h → w.send k w.self [x] h = some (.ok y,t) → P x t)
    (ok : Allows w n (setter k f) s (.normal v) post) : P v post.heap := by
  have h := ok.1
  match n with
  | 0 | 1 | 2 | 3 => cases h
  | n+4 =>
    have eq : (eval w (n+4) (setter k f)).run s =
      (finish (w.send f w.self [] s.heap) >>= fun x =>
        invoke w k w.self [x] >>= fun _ => pure x).run s := by
        have reduce : eval w (n+4) (setter k f) =
            (do let recv ← eval w (n+2) (.node "self" "" [])
                if "setter" == "safe_call" || "setter" == "safe_setter" then
                  if let .null := recv then return .null
                let args ← [selfCall f].mapM (eval w (n+2))
                if "setter".endsWith "setter" then
                  let _ ← invoke w k recv args
                  let some x := args.getLast? | throw Exit.unknown
                  return x
                invoke w k recv args : M V) := rfl
        have me : eval w (n+2) (.node "self" "" []) = pure w.self := rfl
        have suffix : "setter".endsWith "setter" = true := by
          change "setter".toSlice.endsWith "setter" = true
          apply String.Slice.endsWith_string_iff.mpr
          simp
        rw [reduce,me,suffix,List.mapM_cons,List.mapM_nil]
        simp only [bind_assoc,pure_bind]
        rfl
    unfold run at h
    rw [eq,Terminal.step] at h
    cases j : w.send f w.self [] s.heap with
    | none => rw [j] at h; cases h
    | some r =>
      obtain ⟨o,t⟩ := r
      rw [j] at h
      cases o with
      | error => cases h
      | ok x =>
        have call : (invoke w k w.self [x]).run {s with heap:=t} =
          (finish (w.send k w.self [x] t)).run {s with heap:=t} := rfl
        simp only [hit,Terminal.step,call] at h
        cases e : w.send k w.self [x] t with
        | none => rw [e] at h; cases h
        | some p =>
          obtain ⟨z,u⟩ := p
          rw [e] at h
          cases z with
          | error => cases h
          | ok y => cases h; exact frame _ _ _ _ (rhs _ _ j) e
#print axioms assign

def branch (w : World) (key getUser reject : String) (x : V) : M V := do
  modify fun s => {s with locals := write s.locals key x}
  if truthy x then invoke w getUser (read (← get).locals key) []
  else invoke w reject w.self []

theorem guarded {Q R : V → Map → Prop}
    (fetch : ∀ x h, w.send k w.self [] s.heap = some (.ok x,h) → truthy x = true → Q x h)
    (userEdge : ∀ x h y t, Q x h → w.send getUser x [] h = some (.ok y,t) → R y t)
    (dead : ∀ h y t, w.send reject w.self [] h ≠ some (.ok y,t))
    (ok : Allows w n (lookup key k getUser reject) s (.normal v) post) : R v post.heap := by
  have h := ok.1
  match n with
  | 0 | 1 | 2 | 3 | 4 => cases h
  | n+5 =>
    have eq : (eval w (n+5) (lookup key k getUser reject)).run s =
      (finish (w.send k w.self [] s.heap) >>= branch w key getUser reject).run s := by
        have red : eval w (n+5) (lookup key k getUser reject) =
            ((do let x ← invoke w k w.self []
                 modify fun st => {st with locals := write st.locals key x}
                 pure x : M V) >>= fun x =>
               if truthy x then (do invoke w getUser (read (← get).locals key) [])
               else invoke w reject w.self []) := rfl
        rw [red,bind_assoc]
        simp only [bind_assoc,pure_bind]
        rfl
    unfold run at h
    rw [eq,Terminal.step] at h
    cases e : w.send k w.self [] s.heap with
    | none => rw [e] at h; cases h
    | some r =>
      obtain ⟨z,t⟩ := r
      rw [e] at h
      cases z with
      | error => cases h
      | ok x =>
        rw [hit] at h
        let state := {s with heap:=t,locals:=write s.locals key x}
        have splitRun : (branch w key getUser reject x).run {s with heap:=t} =
            (finish (if truthy x then w.send getUser x [] t else w.send reject w.self [] t)).run state := by
          have back : read (write s.locals key x) key = x := by simp [Body.read,Body.write]
          unfold branch
          cases test : truthy x <;> simp only [Bool.false_eq_true,ite_false,ite_true]
          · rfl
          · change (finish (w.send getUser (read (write s.locals key x) key) [] t)).run state = _
            rw [back]
        simp only [splitRun] at h
        generalize ev : (if truthy x then w.send getUser x [] t else w.send reject w.self [] t) = result at h
        cases result with
        | none => cases h
        | some pair =>
          obtain ⟨o,u⟩ := pair
          cases o with
          | error => cases h
          | ok y =>
            cases h
            split at ev
            · exact userEdge _ _ _ _ (fetch _ _ e (by assumption)) ev
            · exact False.elim (dead _ _ _ ev)
#print axioms guarded

structure Pair where
  entry : Expr
  helper : Expr
  lhs : String
  rhs : String
  localKey : String
  fetch : String
  reader : String
  reject : String
  deriving Lean.FromJson

def matchesPair (p : Pair) :=
  Translation.same p.entry (setter p.lhs p.rhs) &&
  Translation.same p.helper (lookup p.localKey p.fetch p.reader p.reject)

theorem linked {Q R : V → Map → Prop} (valid : matchesPair p = true)
    (dispatch : ∀ x t, w.send p.rhs w.self [] s.heap = some (.ok x,t) →
      ∃ fuel locals doneLocals, Allows w fuel p.helper ⟨locals,s.heap⟩ (.normal x) ⟨doneLocals,t⟩)
    (fetch : ∀ x h, w.send p.fetch w.self [] s.heap = some (.ok x,h) → truthy x = true → Q x h)
    (userEdge : ∀ x h y t, Q x h → w.send p.reader x [] h = some (.ok y,t) → R y t)
    (dead : ∀ h y t, w.send p.reject w.self [] h ≠ some (.ok y,t))
    (frame : ∀ x h y t, R x h → w.send p.lhs w.self [x] h = some (.ok y,t) → R x t)
    (ok : Allows w n p.entry s (.normal v) post) : R v post.heap := by
  simp only [matchesPair,Bool.and_eq_true,Translation.exactTree] at valid
  rw [valid.1] at ok
  refine assign (P:=R) ?_ frame ok
  intro x t h
  obtain ⟨fuel,locals,doneLocals,ret⟩ := dispatch x t h
  rw [valid.2] at ret
  exact guarded (s:=⟨locals,s.heap⟩) fetch userEdge dead ret
#print axioms linked
end Cable

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let pairs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Cable.Pair))
  IO.println (Lean.toJson (pairs.map Cable.matchesPair)).compress
