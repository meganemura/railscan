import Translation
import Terminal
open Translation Body
namespace SafeReader

def source (a b : String) : Source :=
  .group (.message true b (.message false a .selfRef))

def Maybe (P : V → Map → Prop) (x : V) (h : Map) := x = .null ∨ P x h

def send (w : World) (k : String) (P Q : V → Map → Prop) :=
  ∀ x h y t, P x h → w.send k x [] h = some (.ok y,t) → Q y t

def tailCall (w : World) (k : String) (x : V) : M V := do
  if true then
    if let .null := x then return .null
  invoke w k x []

theorem notFalse (w : World) : tailCall w k (.bool false) = invoke w k (.bool false) [] := rfl

theorem sound (first : send w a P (Maybe Q)) (second : send w b Q R)
    (entry : P w.self s.heap)
    (ok : observe w n (source a b) s = (.normal v,post)) : Maybe R v post.heap := by
  match n with
  | 0 | 1 | 2 | 3 => cases ok
  | n+4 =>
    have eq : (execute w (n+4) (source a b)).run s =
        (finish (w.send a w.self [] s.heap) >>= tailCall w b).run s := by rfl
    unfold observe at ok
    rw [eq,Terminal.step] at ok
    cases f : w.send a w.self [] s.heap with
    | none => rw [f] at ok; cases ok
    | some out =>
      obtain ⟨z,h⟩ := out
      rw [f] at ok
      cases z with
      | error => cases ok
      | ok x =>
        have hit : (finish (some (.ok x,h))).run s = (.ok x,{s with heap:=h}) := rfl
        rw [hit] at ok
        by_cases nil : x = .null
        · subst x; cases ok; exact Or.inl rfl
        have receiver := (first _ _ _ _ entry f).resolve_left nil
        have invokeEq : (tailCall w b x).run {s with heap:=h} =
          (finish (w.send b x [] h)).run {s with heap:=h} := by
          cases x <;> first | rfl | contradiction
        simp only [invokeEq] at ok
        cases j : w.send b x [] h with
        | none => rw [j] at ok; cases ok
        | some r =>
          obtain ⟨u,t⟩ := r
          rw [j] at ok
          cases u with
          | error => cases ok
          | ok y => cases ok; exact Or.inr (second _ _ _ _ receiver j)
#print axioms sound

structure Evidence where
  ir : Expr
  a : String
  b : String
  middle : String
  owner : String
  finalType : String
  declared : String
  nullable : Bool
  deriving Lean.FromJson

def check (r : Evidence) :=
  full (source r.a r.b) r.ir && r.middle == r.owner && r.finalType == r.declared && r.nullable

theorem verified (T : String → V → Map → Prop)
    (valid : check r = true)
    (first : send w r.a P (Maybe (T r.middle)))
    (second : send w r.b (T r.owner) (Maybe (T r.finalType)))
    (entry : P w.self s.heap)
    (ok : Allows w n r.ir s (.normal v) post) :
    r.nullable = true ∧ Maybe (T r.declared) v post.heap := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at valid
  obtain ⟨⟨⟨shape,mid⟩,target⟩,opt⟩ := valid
  rw [←mid,target] at second
  have h := sound first second entry ((fullBridge w n _ r.ir shape s post _).mp ok).1
  exact ⟨opt,h.elim Or.inl id⟩
#print axioms verified
end SafeReader

def main (args : List String) : IO Unit := do
  let input ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse input >>= Lean.fromJson? (α := List SafeReader.Evidence))
  IO.println (Lean.toJson (rows.map SafeReader.check)).compress
