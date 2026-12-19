import StructRead
open StructRead
namespace StructState
variable {α : Type} {has : String → α → Prop}

-- An argument absent after positional/keyword binding becomes Ruby nil.
inductive Bind (has : String → α → Prop) (nilVal : α) :
    List String → List (Option α) → List α → Prop where
  | done : Bind has nilVal [] [] []
  | given : has t x → Bind has nilVal ts supplied xs →
      Bind has nilVal (t::ts) (some x::supplied) (x::xs)
  | absent : Bind has nilVal ts supplied xs →
      Bind has nilVal (t::ts) (none::supplied) (nilVal::xs)

def May (has : String → α → Prop) (nilVal : α) (t : String) (x : α) :=
  x = nilVal ∨ has t x

theorem bound (b : Bind has nilVal ts args xs) :
    Typed (May has nilVal) ts xs := by
  induction b with
  | done => exact .done
  | given ok _ ih => exact .cons (.inr ok) ih
  | absent _ ih => exact .cons (.inl rfl) ih

-- Index is the resolved slot, regardless of which alias performed the write.
inductive Writes (has : String → α → Prop) (ts : List String) (xs : List α) :
    List α → Prop where
  | start : Writes has ts xs xs
  | put : Writes has ts xs ys → ts[i]? = some t → has t x →
      Writes has ts xs (ys.set i x)

theorem replace (typed : Typed has ts xs) (slot : ts[i]? = some t) (ok : has t x) :
    Typed has ts (xs.set i x) := by
  induction typed generalizing i with
  | done => simp at slot
  | cons first _ ih =>
    cases i with
    | zero =>
      simp at slot
      subst t
      exact .cons ok (by assumption)
    | succ j => exact .cons first (ih (i:=j) slot)

theorem stable (initial : Typed has ts xs) (trace : Writes has ts xs ys) :
    Typed has ts ys := by
  induction trace with
  | start => exact initial
  | put _ slot ok ih => exact replace ih slot ok

theorem read (initial : Typed has ts xs) (trace : Writes has ts xs ys)
    (unique : fs.Nodup) (decl : (name,t) ∈ fs.zip ts)
    (lookup : ReadByName name fs ys v) : has t v :=
  project (stable initial trace) lookup unique decl

theorem optional (b : Bind has nilVal ts args xs)
    (trace : Writes (May has nilVal) ts xs ys)
    (unique : fs.Nodup) (decl : (name,t) ∈ fs.zip ts)
    (lookup : ReadByName name fs ys v) : May has nilVal t v :=
  read (bound b) trace unique decl lookup

example : Bind (fun _ (b : Bool) => b = true) false ["required"] [none] [false] ∧
    ¬ Typed (fun _ (b : Bool) => b = true) ["required"] [false] := by
  refine ⟨.absent .done,?_⟩
  intro bad
  cases bad with
  | cons h _ => contradiction
#print axioms read
#print axioms optional

structure Evidence where
  fields : List String
  source : List String
  supplied : Nat
  constructor : List (String × String)
  readers : List (String × String)
  closed : Bool
  typedWrites : Bool
  deriving Lean.FromJson

def accept (e : Evidence) :=
  e.closed && e.typedWrites && decide e.fields.Nodup &&
  e.fields.length == e.source.length && e.supplied == e.fields.length &&
  e.constructor == e.fields.zip e.source && e.readers == e.constructor

theorem applied (ok : accept e = true)
    (init : e.closed = true → Typed has e.source xs)
    (writes : e.typedWrites = true → Writes has e.source xs ys)
    (decl : (name,t) ∈ e.readers) (get : ReadByName name e.fields ys v) :
    (name,t) ∈ e.constructor ∧ has t v := by
  simp only [accept,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
  rw [ok.2] at decl
  refine ⟨decl,?_⟩
  rw [ok.1.2] at decl
  obtain ⟨⟨⟨⟨⟨⟨closed,typed⟩,unique⟩,_⟩,_⟩,_⟩,_⟩ := ok
  exact read (init closed) (writes typed) unique decl get
#print axioms applied
end StructState

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List StructState.Evidence))
  IO.println (Lean.toJson (cases.map StructState.accept)).compress
