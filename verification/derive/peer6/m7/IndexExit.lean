namespace IndexExit
inductive V where
  | number (n : Int)
  | text (s : String)
  | null
  | other
def result (v : V) := v = .null ∨ ∃ n : Int, n ≠ 0 ∧ v = .number n
def change (n : Int) := if n = 0 then V.null else V.number n

theorem changeBound (n) : result (change n) := by
  unfold change
  split
  · exact .inl rfl
  · exact .inr ⟨_, by assumption, rfl⟩

-- A transaction can swallow a rollback. A successful update skips the
-- fallback insert and the trailing unless then evaluates to nil.
inductive Refresh : V → Prop where
  | rollback : Refresh .null
  | skip (n : Int) : n ≠ 0 → Refresh .null
  | insert (m : Int) : change n = .null → Refresh (change m)
inductive Reindex : V → V → Prop where
  | absent : Reindex .null .null
  | run : Refresh v → Reindex (.text s) v

theorem refreshBound (h : Refresh v) : result v := by
  cases h with
  | insert m _ => exact changeBound m
  | _ => exact .inl rfl

theorem reindexBound (h : Reindex body v) : result v := by
  cases h with
  | absent => exact .inl rfl
  | run h => exact refreshBound h

def bind (v : V) := v = .null ∨ (∃ n, v = .number n) ∨ ∃ s, v = .text s
theorem statements (q : String) (id : Int) (a b : V)
    (ha : bind a) (hb : bind b) :
    ∀ row ∈ [[V.text q,.number id,a,b],[.text q,a,b,.number id],[.text q,.number id]],
      ∀ v ∈ row, bind v := by
  have hi : bind (.number id) := .inr (.inl ⟨_,rfl⟩)
  have hq : bind (.text q) := .inr (.inr ⟨_,rfl⟩)
  simp [ha,hb,hi,hq]
#print axioms reindexBound
#print axioms statements
end IndexExit

namespace IndexExit
inductive Slot where
  | create | execute | arg | reindex | remove | sanitize | input | predicate | update
def stringOpt (v : V) := v = .null ∨ ∃ s, v = .text s
def spelling : Slot → String
  | .input | .sanitize | .predicate => "::String?"
  | .arg => "::String | ::Integer | nil"
  | _ => "::Integer?"
def denotes (ty : String) (v : V) :=
  (ty = "::String?" ∧ stringOpt v) ∨
  (ty = "::String | ::Integer | nil" ∧ bind v) ∨
  (ty = "::Integer?" ∧ (v = .null ∨ ∃ i, v = .number i))
inductive Evidence : Slot → V → Prop where
  | sql : s = Slot.create ∨ s = .execute ∨ s = .remove → Evidence s (change n)
  | arg : bind v → Evidence .arg v
  | text : s = Slot.input ∨ s = .sanitize ∨ s = .predicate → stringOpt v → Evidence s v
  | update : Refresh v → Evidence .update v
  | reindex : Reindex body v → Evidence .reindex v

theorem integer (h : result v) : denotes "::Integer?" v := by
  refine .inr (.inr ⟨rfl, ?_⟩)
  rcases h with e | ⟨n,_,e⟩
  · exact .inl e
  · exact .inr ⟨n,e⟩

theorem emitted (h : Evidence s v) : denotes (spelling s) v := by
  cases h with
  | sql h => rcases h with rfl | rfl | rfl <;> exact integer (changeBound _)
  | arg h => exact .inr (.inl ⟨rfl,h⟩)
  | text h x => rcases h with rfl | rfl | rfl <;> exact .inl ⟨rfl,x⟩
  | update h => exact integer (refreshBound h)
  | reindex h => exact integer (reindexBound h)
#print axioms emitted
end IndexExit
open IndexExit
namespace IndexExit
def target : Slot → String × String
  | .create => ("create_in_search_index","return")
  | .execute => ("execute_sql_with_binds","return")
  | .arg => ("execute_sql_with_binds","statement")
  | .reindex => ("reindex","return")
  | .remove => ("remove_from_search_index","return")
  | .sanitize => ("sanitize_for_index","return")
  | .input => ("sanitize_for_index","text")
  | .predicate => ("searchable?","return")
  | .update => ("update_in_search_index","return")

theorem unique (a b : Slot) (h : target a = target b) : a = b := by
  cases a <;> cases b <;> first | rfl | exact absurd h (by decide)

def canonical (s : Slot) :=
  match spelling s with
  | "::String?" => "::String | nil"
  | "::Integer?" => "::Integer | nil"
  | _ => "::Integer | ::String | nil"

def decoded (ty : String) (v : V) :=
  (ty = "::String | nil" ∧ stringOpt v) ∨
  (ty = "::Integer | ::String | nil" ∧ bind v) ∨
  (ty = "::Integer | nil" ∧ (v = .null ∨ ∃ i, v = .number i))

theorem reread (e : Evidence s v) (k : target s = target t)
    (h : observed = canonical t) : decoded observed v := by
  have p := emitted e
  rw [← unique s t k] at h
  subst observed
  cases s <;> simp +decide [decoded,denotes] at p ⊢ <;> exact p
#print axioms reread
end IndexExit

def main : IO Unit := do
  for s in ([.create,.execute,.arg,.reindex,.remove,.sanitize,.input,.predicate,.update] : List Slot) do
    IO.println (String.intercalate "\t" ["::Leaf::Searchable","false",(target s).1,(target s).2,spelling s,canonical s])
