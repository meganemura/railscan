import NegotiationCore
open Body Terminal Negotiation
namespace Scalar

def tag (key : String) : String :=
  match (key.splitOn ":")[3]? with
  | some "to_i" => "::Integer"
  | some "to_s" | some "upcase" => "::String"
  | some m => if ["session?","oauth_token?","admin?","present?","get?","head?",
      "empty?","before?","trashed?","include?","!=","!","==","key?","secure_compare"].contains m then "bool" else ""
  | _ => ""

def has (ty : String) (v : V) :=
  Choice.admits (fun _ _ _ => False) [] v (Choice.decode ty)

def checkTy (ty : String) : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e => match e with
    | .node "seq" "" [x] => checkTy ty n x
    | .node "and" _ [l,r] | .node "or" _ [l,r] =>
      checkTy ty n l && checkTy ty n r
    | .node "call" k (r::args) =>
      ty != "" && tag k == ty && Choice.guardOK 32 r && args.all (Choice.guardOK 32)
    | _ => false

def API (w : World) (keys : List String) :=
  ∀ k ∈ keys, ∀ recv argv before v after,
    w.send k recv argv before = some (.ok v,after) → has (tag k) v

def keys : Nat → Expr → List String
  | 0,_ => []
  | n+1,e => match e with
    | .node "seq" "" [x] => keys n x
    | .node "and" _ [l,r] | .node "or" _ [l,r] => keys n l ++ keys n r
    | .node "call" k (_::_) => [k]
    | _ => []

theorem sound (d) : ∀ e, checkTy ty d e = true → API w (keys d e) →
    ∀ n, Good (has ty) (eval w n e) := by
  induction d with
  | zero => simp [checkTy]
  | succ d ih =>
    intro e ok api n
    cases n with
    | zero => exact ⟨(by intro s v t h; cases h),(by intro s v t h; cases h)⟩
    | succ n =>
      rw [checkTy.eq_def] at ok
      dsimp only at ok
      split at ok
      · exact ih _ ok api n
      · simp only [Bool.and_eq_true] at ok
        rw [eval]
        apply Negotiation.next (ih _ ok.1 (fun k hk => api k (List.mem_append_left _ hk)) n)
        intro v hv
        split
        · exact done hv
        · exact ih _ ok.2 (fun k hk => api k (List.mem_append_right _ hk)) n
      · simp only [Bool.and_eq_true] at ok
        rw [eval]
        apply Negotiation.next (ih _ ok.1 (fun k hk => api k (List.mem_append_left _ hk)) n)
        intro v hv
        split
        · exact done hv
        · exact ih _ ok.2 (fun k hk => api k (List.mem_append_right _ hk)) n
      · rename_i k r args
        simp only [Bool.and_eq_true,beq_iff_eq] at ok
        have recv := Choice.guardSound _ _ ok.1.2
        have argv := fun x hx => Choice.guardSound _ x (List.all_eq_true.mp ok.2 x hx)
        constructor
        · rw [eval]
          apply Terminal.bind (recv w n)
          intro v
          apply Terminal.bind (many w n args argv)
          intro vs
          exact invokeClean _ _ _ _
        · intro s v t h
          have a : Allows w (n+2) (direct k r args) s (.normal v) t :=
            ⟨by change outcome ((eval w (n+1) (.node "call" k (r::args))).run s) = _; rw [h]; rfl,by simp⟩
          obtain ⟨rv,av,pre,send⟩ := terminal (noReturn recv argv) a
          rw [← ok.1.1.2]
          exact api k (by simp [keys]) rv av pre v _ send
      · contradiction
#print axioms sound

theorem checked (ok : checkTy ty 32 e = true) (api : API w (keys 32 e))
    (normal : Allows w n e s (.normal v) t) : has ty v := by
  have g := sound 32 e ok api n
  have h := normal.1
  change outcome ((eval w n e).run s) = _ at h
  cases eq : (eval w n e).run s with
  | mk z u =>
    rw [eq] at h
    cases z with
    | ok => cases h; exact g.2 s _ _ eq
    | error ex => cases ex <;> cases h; exact False.elim (g.1 s _ u eq)
#print axioms checked
end Scalar

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  for r in rows do
    let candidates := ["bool","::String","::Integer"].filter fun t => Scalar.checkTy t 32 r.expr
    if let [ty] := candidates then
      let sites := Scalar.keys 32 r.expr
      IO.println (Lean.toJson (r.line,ty,sites)).compress
