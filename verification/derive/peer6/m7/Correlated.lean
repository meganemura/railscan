import ChoiceCore
open Body Terminal
namespace Correlated

def Frame {α : Type} (m : M α) :=
  ∀ s x t, m.run s = (.ok x,t) → t.locals = s.locals

theorem keep {α β : Type} {m : M α} {f : α → M β}
    (hm : Frame m) (hf : ∀ x, Frame (f x)) : Frame (m >>= f) := by
  intro s y t h
  change (ExceptT.bindCont f (m.run s).1).run (m.run s).2 = _ at h
  cases eq : m.run s with
  | mk r u =>
    rw [eq] at h
    cases r with
    | error => cases h
    | ok x => exact (hf x u y t h).trans (hm s x u eq)

theorem fixed {α : Type} (x : α) : Frame (pure x) := by
  intro s y t eq
  cases eq
  rfl

theorem send (w k r vs) : Frame (invoke w k r vs) := by
  intro s v t h
  change (finish (w.send k r vs s.heap)).run s = _ at h
  generalize w.send k r vs s.heap = z at h
  match z with
  | none | some (.error _,_) => cases h
  | some (.ok _,_) => cases h; rfl

def safe : Nat → Expr → Bool
  | 0,_ => false
  | d+1,e => match e with
    | .node "get" _ [] | .node "constant" _ [] => true
    | .node "seq" "" [x] | .node "call" _ [x] => safe d x
    | .node "and" _ [x,y] | .node "call" _ [x,y] => safe d x && safe d y
    | _ => false

theorem frame (d) : ∀ e, safe d e = true → ∀ n, Frame (eval w n e) := by
  induction d with
  | zero => simp [safe]
  | succ d ih =>
    intro e ok n
    cases n with
    | zero => intro s v t h; cases h
    | succ n =>
      rw [safe.eq_def] at ok
      dsimp only at ok
      split at ok
      · intro s v t h; cases h; rfl
      · rw [eval]; simp only [List.mapM_nil,pure_bind]; exact send _ _ _ _
      · exact ih _ ok n
      · rw [eval]
        apply keep (ih _ ok n)
        intro v
        exact send _ _ _ _
      · simp only [Bool.and_eq_true] at ok
        rw [eval]
        apply keep (ih _ ok.1 n)
        intro v
        split
        · exact fixed _
        · exact ih _ ok.2 n
      · simp only [Bool.and_eq_true] at ok
        rw [eval]
        apply keep (ih _ ok.1 n)
        intro v
        apply keep
        · rw [List.mapM_cons]
          apply keep (ih _ ok.2 n)
          intro x
          simp only [List.mapM_nil,pure_bind]
          exact fixed _
        · intro vs; exact send _ _ _ _
      · contradiction
#print axioms frame
theorem stable (d) : ∀ e, safe d e = true → Stable e := by
  induction d with
  | zero => simp [safe]
  | succ d ih =>
    intro e ok w n
    cases n with
    | zero => intro s v t h; cases h
    | succ n =>
      rw [safe.eq_def] at ok
      dsimp only at ok
      split at ok
      · intro s v t h; cases h
      · rw [eval]; simp only [List.mapM_nil,pure_bind]; exact invokeClean _ _ _ _
      · exact ih _ ok w n
      · rw [eval]
        apply Terminal.bind (ih _ ok w n)
        intro v
        exact invokeClean _ _ _ _
      · simp only [Bool.and_eq_true] at ok
        rw [eval]
        apply Terminal.bind (ih _ ok.1 w n)
        intro v
        split
        · exact pureClean _
        · exact ih _ ok.2 w n
      · simp only [Bool.and_eq_true] at ok
        rw [eval]
        apply Terminal.bind (ih _ ok.1 w n)
        intro v
        apply Terminal.bind
        · rw [List.mapM_cons]
          apply Terminal.bind (ih _ ok.2 w n)
          intro x
          simp only [List.mapM_nil,pure_bind]
          exact pureClean _
        · intro vs; exact invokeClean _ _ _ _
      · contradiction
#print axioms stable

def program (guard : Expr) (key arg : String) :=
  Choice.branch guard (.node "seq" "" [.node "constant" key []])
    (.node "seq" "" [.node "get" arg []])

def IsText (v : V) := ∃ x, v = .str x

def Contract (w : World) (key : String) :=
  ∀ h v h', w.send key w.self [] h = some (.ok v,h') → IsText v

theorem relation (stable : Stable c) (same : safe 32 c = true)
    (constant : Contract w k)
    (ok : Allows w fuel (program c k arg) s (.normal v) t) :
    IsText v ∨ v = read s.locals arg := by
  obtain ⟨n,mid,b,ran,selected⟩ := Choice.selected stable ok
  have kept := frame 32 c same _ _ _ _ ran
  split at selected
  · left
    have h := selected.1
    match n with
    | 0 | 1 => cases h
    | n+2 =>
      change outcome ((finish (w.send k w.self [] mid.heap)).run mid) = _ at h
      cases eq : w.send k w.self [] mid.heap with
      | none => rw [eq] at h; cases h
      | some z =>
        obtain ⟨r,u⟩ := z
        rw [eq] at h
        cases r with
        | error => cases h
        | ok => cases h; exact constant _ _ _ eq
  · right
    have h := selected.1
    match n with
    | 0 | 1 => cases h
    | n+2 =>
      change (Outcome.normal (read mid.locals arg),mid) = (Outcome.normal v,t) at h
      cases h
      rw [kept]

def Allowed (nullable : Bool) (v : V) := IsText v ∨ (nullable = true ∧ v = .null)

theorem overload (stable : Stable c) (same : safe 32 c = true)
    (constant : Contract w k) (input : Allowed nullable (read s.locals arg))
    (ok : Allows w fuel (program c k arg) s (.normal v) t) : Allowed nullable v := by
  rcases relation stable same constant ok with h|h
  · exact Or.inl h
  · exact h.symm ▸ input
#print axioms overload

def args (keywords nullable : Bool) :=
  let ty := if nullable then "::String?" else "::String"
  let extra := if keywords then ", user: ::User?, admin_confirmed: bool" else ""
  "(" ++ ty ++ extra ++ ") -> " ++ ty

def render (name : String) (kw : Bool) :=
  "  def " ++ name ++ ": " ++ args kw false ++ "\n    | " ++ args kw true ++ "\n"

def check : Expr → Bool
  | .node "seq" "" [.node "if" "" [c,.node "seq" "" [.node "constant" k []],
      .node "seq" "" [.node "get" "scope" []]]] =>
    safe 32 c && (k.splitOn ":")[3]? == some "FULL"
  | _ => false

def Uses (w : World) (e : Expr) :=
  ∀ c k, e = program c k "scope" → Contract w k

theorem checked (h : check e = true) (api : Uses w e)
    (run : Allows w n e s (.normal v) t) :
    ∀ nullable, Allowed nullable (read s.locals "scope") → Allowed nullable v := by
  intro nullable input
  unfold check at h
  split at h
  · simp only [Bool.and_eq_true] at h
    exact overload (stable _ _ h.1) h.1 (api _ _ rfl) input run
  · contradiction

def file :=
  "module ::Oauth::Scoped::ClassMethods\n" ++ render "without_admin" false ++
    render "grantable_scope" true ++ "end\n"

def verify (a b : Expr) (rbs : String) := check a && check b && rbs == file

theorem both (h : verify a b rbs = true) (api : Uses w a ∧ Uses w b)
    (run : Allows w n a s (.normal v) t ∨ Allows w n b s (.normal v) t) :
    rbs = file ∧ ∀ nullable, Allowed nullable (read s.locals "scope") → Allowed nullable v := by
  simp only [verify,Bool.and_eq_true,beq_iff_eq] at h
  refine ⟨h.2,?_⟩
  rcases run with ha|hb
  · exact checked h.1.1 api.1 ha
  · exact checked h.1.2 api.2 hb
#print axioms both

-- A false equality with ADMIN gives nil back, even under a valid FULL contract.
def witness : World where
  self := .obj 1
  send k _ _ h := some (.ok (if k == "eq" then .bool false else .str k),h)
  permits := fun _ _ => true
  standardError := fun _ => none
  rollback := fun _ => none

def exampleBody := program (.node "call" "eq" [.node "get" "scope" [],
  .node "constant" "ADMIN" []]) "FULL" "scope"

theorem firstOnly :
    Contract witness "FULL" ∧
    Allows witness 6 exampleBody {locals := [("scope",.null)]} (.normal .null)
      {locals := [("scope",.null)]} ∧ ¬ Allowed false .null := by
  refine ⟨?_,⟨rfl, by simp⟩,?_⟩
  · intro h v t eq
    change some (Except.ok (V.str "FULL"),h) = some (Except.ok v,t) at eq
    cases eq
    exact ⟨_,rfl⟩
  · simp [Allowed,IsText]
#print axioms firstOnly
end Correlated

def main (args : List String) : IO Unit := do
  let dir := args.head!
  let raw ← IO.FS.readFile (dir ++ "/pair.json")
  let [a,b] ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Expr))
    | throw (IO.userError "pair required")
  let file ← IO.FS.readFile (dir ++ "/pair.rbs")
  unless Correlated.verify a b file do throw (IO.userError "contract mismatch")
  for bad in [file.replace "    | (::String?) -> ::String?\n" "", file.replace " -> ::String?" " -> ::String", file ++ file] do
    if Correlated.verify a b bad then throw (IO.userError "accepted changed overload")
  IO.println "checked both overloads"
