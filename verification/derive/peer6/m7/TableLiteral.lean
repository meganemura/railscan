import NestedFrame
open Body NestedFrame
namespace TableLiteral
inductive Cell where
  | scalar (value : String)
  | words (items : List String)
  deriving Lean.FromJson

def cell : Cell → V
  | .scalar s => .str s
  | .words xs => .array (xs.map V.str)

def field (v : V) := text v ∨ ∃ xs, v = .array xs ∧ valid text xs

def pairs (a b : V → Prop) : List V → Prop
  | [] => True
  | k::v::xs => a k ∧ b v ∧ pairs a b xs
  | [_] => False

def pack (key : String → V) (f : α → V) (xs : List (String × α)) :=
  xs.flatMap fun (k,v) => [key k, f v]

theorem packed (k : String → V) (f : α → V)
    (keys : ∀ x, a (k x)) (values : ∀ y, b (f y)) (xs : List (String × α)) :
    pairs a b (pack k f xs) := by
  induction xs with
  | nil => trivial
  | cons p ps ih => exact ⟨keys p.1,values p.2,ih⟩

def sym (v : V) := ∃ k, v = .sym k
def hashOf (a b : V → Prop) (v : V) := ∃ xs, v = .hash false xs ∧ pairs a b xs

inductive Shape where
  | records (rows : List (List (String × Cell)))
  | table (rows : List (String × List (String × String)))
  deriving Lean.FromJson

def value : Shape → V
  | .records rows => .array (rows.map fun r => .hash false (pack V.str cell r))
  | .table rows => .hash false (pack V.sym (fun r => .hash false (pack V.sym V.str r)) rows)

def recordType := "::Array[::Hash[::String, ::String | ::Array[::String]]]"
def tableType := "::Hash[::Symbol, ::Hash[::Symbol, ::String]]"
def fits (ty : String) (v : V) : Prop :=
  (ty = recordType ∧ ∃ xs, v = .array xs ∧ valid (hashOf text field) xs) ∨
  (ty = tableType ∧ hashOf sym (hashOf sym text) v)

def name : Shape → String
  | .records _ => recordType
  | .table _ => tableType

theorem initial (s : Shape) : fits (name s) (value s) := by
  cases s with
  | records rs =>
    refine .inl ⟨rfl,_,rfl,?_⟩
    intro x hx
    obtain ⟨r,_,rfl⟩ := List.mem_map.mp hx
    refine ⟨_,rfl,packed _ _ (fun k => ⟨k,rfl⟩) ?_ r⟩
    intro y
    cases y with
    | scalar t => exact .inl ⟨t,rfl⟩
    | words ts =>
      refine .inr ⟨_,rfl,?_⟩
      intro x hx
      obtain ⟨t,_,rfl⟩ := List.mem_map.mp hx
      exact ⟨t,rfl⟩
  | table rs =>
    refine .inr ⟨rfl,_,rfl,packed _ _ (fun k => ⟨k,rfl⟩) ?_ rs⟩
    exact fun r => ⟨_,rfl,packed _ _ (fun k => ⟨k,rfl⟩) (fun v => ⟨v,rfl⟩) r⟩

structure Row where
  key : String
  shape : Shape
  retained : Bool
  deriving Lean.FromJson

def check (r : Row) (d : String × String) :=
  r.retained && r.key == d.1 && name r.shape == d.2

-- One recursively materialized snapshot for the root per affected write.
theorem checked (ok : check r d = true) (init : h i = [value r.shape])
    (steps : r.retained = true → ∀ c ∈ cs, i = c.target → valid (fits d.2) c.contents) :
    r.key = d.1 ∧ preserved (fits d.2) i h cs := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.1.2,exactly.mpr ⟨?_,steps ok.1.1⟩⟩
  rw [init,← ok.2]
  intro x hx
  rw [List.mem_singleton.mp hx]
  exact initial _
#print axioms checked
end TableLiteral
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (TableLiteral.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => TableLiteral.check r d)).compress
