import Terminal
open Body
namespace NoReturn
def Clean (m : M α) := ∀ s v post, m.run s ≠ (.error (.ret v),post)

theorem pureOk (x : α) : Clean (pure x) := by
  intro s v post eq
  change (Except.ok x,s) = (Except.error (Exit.ret v),post) at eq
  cases eq

theorem bindOk {m : M α} (first : Clean m) {k : α → M β} (next : ∀ a, Clean (k a)) :
    Clean (m >>= k) := by
  intro s v post h
  have eq : (m >>= k).run s =
      match m.run s with
      | (.ok x,t) => (k x).run t
      | (.error e,t) => (.error e,t) := by
    change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _
    cases (m.run s) with
    | mk a t => cases a <;> rfl
  rw [eq] at h
  cases hm : m.run s with
  | mk a t =>
    rw [hm] at h
    cases a with
    | ok x => exact next x t v post h
    | error e => cases h; exact first _ _ _ hm

theorem listOk {xs : List Expr} {f : Expr → M V}
    (each : ∀ x ∈ xs, Clean (f x)) : Clean (xs.mapM f) := by
  induction xs with
  | nil => rw [List.mapM_nil]; exact pureOk _
  | cons x xs ih =>
    rw [List.mapM_cons]
    exact bindOk (each x (by simp)) fun _ =>
      bindOk (ih (fun y h => each y (by simp [h]))) fun _ => pureOk _

theorem sendOk (w : World) (key : String) (recv : V) (args : List V) :
    Clean (invoke w key recv args) := by
  intro s v post h
  change (finish (w.send key recv args s.heap)).run s = _ at h
  cases e : w.send key recv args s.heap with
  | none => rw [e] at h; cases h
  | some pair =>
    rw [e] at h
    obtain ⟨out,heap⟩ := pair
    cases out <;> cases h

def supported : Nat → Expr → Bool
  | 0, _ => false
  | n+1, .node op _ xs =>
    match op, xs with
    | "nil", [] | "self", [] | "true", [] | "false", [] | "str", []
    | "sym", [] | "get", [] | "field", [] | "int", [] => true
    | "seq", [x] => supported n x
    | "call", r::args => supported n r && args.all (supported n)
    | "array", es | "kwargs", es | "hash", es | "constant", es => es.all (supported n)
    | "if", [t,l,r] => supported n t && supported n l && supported n r
    | "or", [l,r] => supported n l && supported n r
    | _,_ => false

theorem unknownOk : Clean (throw Exit.unknown : M V) := by
  intro s v post h
  change (Except.error Exit.unknown,s) = (Except.error (Exit.ret v),post) at h
  cases h

theorem cleanEval (ok : supported depth e = true) (w : World) (fuel : Nat) :
    Clean (eval w fuel e) := by
  induction depth generalizing e fuel with
  | zero => simp [supported] at ok
  | succ d ih =>
    cases fuel with
    | zero => exact unknownOk
    | succ n =>
      have many : ∀ xs : List Expr, xs.all (supported d) = true →
          Clean (xs.mapM (eval w n)) := fun xs h =>
        listOk fun x hx => ih (List.all_eq_true.mp h x hx) n
      cases e with
      | node op a xs =>
        unfold supported at ok
        split at ok
        all_goals first
          | contradiction
          | exact pureOk _
          | exact ih ok n
          | (intro s v post h; cases h)
          | skip
        · simp only [eval]; split
          · exact pureOk _
          · exact unknownOk
        · rename_i r args
          obtain ⟨recv,argv⟩ := Bool.and_eq_true_iff.mp ok
          exact bindOk (ih recv n) (k:=fun v => do
            let values ← args.mapM (eval w n)
            invoke w a v values) fun v =>
              bindOk (many args argv) (k:=invoke w a v) (sendOk w a v)
        · exact bindOk (many xs ok) (k:=fun vs => pure (V.array vs)) fun _ => pureOk _
        · exact bindOk (many xs ok) (k:=fun vs => pure (V.hash true vs)) fun _ => pureOk _
        · exact bindOk (many xs ok) (k:=fun vs => pure (V.hash false vs)) fun _ => pureOk _
        · exact bindOk (many xs ok) (k:=invoke w a w.self) (sendOk w a w.self)
        · rename_i t l r
          simp only [Bool.and_eq_true] at ok
          apply bindOk (ih ok.1.1 n) (k:=fun v => if truthy v then eval w n l else eval w n r)
          intro v
          split
          · exact ih ok.1.2 n
          · exact ih ok.2 n
        · rename_i l r
          obtain ⟨left,right⟩ := Bool.and_eq_true_iff.mp ok
          apply bindOk (ih left n) (k:=fun v => if truthy v == true then pure v else eval w n r)
          intro v
          split
          · exact pureOk _
          · exact ih right n
#print axioms cleanEval
end NoReturn

namespace NoReturn
def safeSite (e : Expr) : Bool :=
  match e with
  | .node "seq" "" [.node "call" _ (r::args)] =>
    supported 64 r && args.all (supported 64)
  | _ => false

theorem eliminate (ok : safeSite (Terminal.direct k r args) = true) :
    Terminal.NoRet w s r args := by
  change (supported 64 r && args.all (supported 64)) = true at ok
  obtain ⟨a,b⟩ := Bool.and_eq_true_iff.mp ok
  intro n v post
  have h : Clean (Terminal.inputs w n r args) := by
    unfold Terminal.inputs
    apply bindOk (cleanEval a w n)
    intro x
    apply bindOk (listOk (f:=eval w n) (xs:=args) (fun y hy =>
      cleanEval (List.all_eq_true.mp b y hy) w n))
    intro ys
    exact pureOk _
  exact h s v post
#print axioms eliminate
end NoReturn
