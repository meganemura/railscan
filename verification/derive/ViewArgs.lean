import Lean.Data.Json
namespace ViewArgs
structure Site where
  supplied : Nat
  required : Nat
  total : Nat
  keys : List String
  needs : List (String × String)
  allowed : List String
deriving Lean.FromJson

def accepts (s : Site) : Bool :=
  decide (s.required ≤ s.supplied ∧ s.supplied ≤ s.total ∧ s.keys.Nodup ∧
    (∀ k ∈ s.keys, k ∈ s.allowed) ∧
    ∀ p ∈ s.needs, p.1 ∈ s.keys → p.2 ∈ s.keys)

theorem required_key {s} (h : accepts s = true) {parent child : String}
    (dep : (parent, child) ∈ s.needs) (present : parent ∈ s.keys) :
    child ∈ s.keys := by
  unfold accepts at h
  exact (of_decide_eq_true h).2.2.2.2 _ dep present

theorem required_present {s i} (h : accepts s = true) (req : i < s.required) :
    i < s.supplied := by
  simp [accepts] at h
  omega

theorem uses_default {s i} (h : accepts s = true)
    (missing : s.supplied ≤ i) (slot : i < s.total) : s.required ≤ i ∧ i < s.total := by
  simp [accepts] at h
  omega

-- Bound possible fields through option writes and deletes. Missing is
-- permitted, present nil still needs an admissible field type.
abbrev Record (V : Type) := String → Option V
def valid {V} (fits : String → V → Prop) (r : Record V) :=
  ∀ k v, r k = some v → fits k v

def write {V} (r : Record V) (k : String) (v : Option V) : Record V :=
  fun j => if j = k then v else r j

theorem preserved {V} {fits : String → V → Prop} {r : Record V}
    (h : valid fits r) {k v} (field : ∀ x, v = some x → fits k x) :
    valid fits (write r k v) := by
  intro j x hj
  by_cases eq : j = k
  · subst j
    exact field x (by simpa [write] using hj)
  · exact h j x (by simpa [write,eq] using hj)

theorem sequence {V} {fits : String → V → Prop} {r : Record V}
    (h : valid fits r) (ops : List (String × Option V))
    (fields : ∀ op ∈ ops, ∀ x, op.2 = some x → fits op.1 x) :
    valid fits (ops.foldl (fun a op => write a op.1 op.2) r) := by
  induction ops generalizing r with
  | nil => exact h
  | cons op tail ih =>
    exact ih (preserved h (fields op (by simp))) (fun y hy => fields y (by simp [hy]))
end ViewArgs
#print axioms ViewArgs.required_key
#print axioms ViewArgs.sequence
#print axioms ViewArgs.required_present
#print axioms ViewArgs.uses_default
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok rows := Lean.Json.parse data >>= Lean.fromJson? (α := List ViewArgs.Site)
    | throw (IO.userError "bad evidence")
  unless !rows.isEmpty && rows.all ViewArgs.accepts do
    throw (IO.userError "invalid view call")
