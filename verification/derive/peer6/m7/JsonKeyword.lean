import Document
open Lean
namespace JsonKeyword

structure Schema where
  name : String
  redirects : String
  atoms : List String
  deriving Lean.FromJson

def aliasName := "::oauth_json_value"
def grammar := ["nil","bool","::String","::Integer","::Float",
  "::Array[::oauth_json_value]","::Hash[::String, ::oauth_json_value]"]

def check (r : Schema) :=
  r.name == "::String?" && r.redirects == aliasName && r.atoms == grammar
def Tree (P : Json → Prop) : Std.DTreeMap.Internal.Impl String (fun _ => Json) → Prop
  | .leaf => True
  | .inner _ _ v l r => P v ∧ Tree P l ∧ Tree P r

structure Closed (a : List String) (P : Json → Prop) : Prop where
  nullV : "nil" ∈ a → P .null
  boolV : "bool" ∈ a → ∀ b, P (.bool b)
  numV : "::Integer" ∈ a → "::Float" ∈ a → ∀ n, P (.num n)
  strV : "::String" ∈ a → ∀ s, P (.str s)
  arrV : "::Array[::oauth_json_value]" ∈ a → ∀ xs, (∀ x ∈ xs.toList, P x) → P (.arr xs)
  objV : "::Hash[::String, ::oauth_json_value]" ∈ a →
    ∀ m, Tree P m.inner.inner → P (.obj m)

theorem total (x : Json) (P : Json → Prop) (c : Closed grammar P) : P x := by
  refine Json.rec (motive_1 := P) (motive_2 := fun xs => ∀ v ∈ xs.toList, P v)
    (motive_3 := fun m => Tree P m.inner.inner) (motive_4 := fun xs => ∀ v ∈ xs, P v)
    (motive_5 := fun t => Tree P t.inner) (motive_6 := Tree P)
    (c.nullV (by decide)) (c.boolV (by decide)) (c.numV (by decide) (by decide))
    (c.strV (by decide)) (c.arrV (by decide)) (c.objV (by decide))
    (fun _ h => h) (fun _ h => h) (by simp) ?_ (fun _ h => h)
    (fun _ _ _ _ _ v l r => ⟨v,l,r⟩) trivial x
  intro y ys hy hys z hz
  rcases List.mem_cons.mp hz with rfl | h
  · exact hy
  · exact hys z h


-- The complete recursive JSON alias denotes every finite JSON value
-- with string keys and the standard Integer/Float number interpretation.
def meaning (r : Schema) (ty : String) (x : Json) :=
  (ty = "::String?" ∧ Document.Name x) ∨
  (ty = aliasName ∧ ∀ P, Closed r.atoms P → P x)

theorem input (ok : check r = true) (fetch : Document.Fetch doc present name uris) :
    meaning r r.name name ∧ meaning r r.redirects uris ∧
    uris = Document.field doc "redirect_uris" := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  obtain ⟨nameOK,source⟩ := Document.fields fetch
  exact ⟨.inl ⟨ok.1.1,nameOK⟩,.inr ⟨ok.1.2,by rw [ok.2]; exact total uris⟩,source⟩

-- Validation is downstream of the constructor argument.
theorem counter (ok : check r = true) (present : String → Bool) :
    ∃ d, Document.Fetch d present .null (.bool false) ∧
      meaning r r.redirects (.bool false) := by
  obtain ⟨d,h⟩ := Document.notArray present
  exact ⟨d,h,(input ok h).2.1⟩
#print axioms input
#print axioms counter
end JsonKeyword
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List JsonKeyword.Schema)
    | throw (IO.userError "bad schemas")
  IO.println (toJson (rows.map JsonKeyword.check)).compress
