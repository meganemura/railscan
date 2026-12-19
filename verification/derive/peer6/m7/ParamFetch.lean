import HashFetch
namespace ParamFetch
open HashFetch (Cell Target resolves)

variable {V : Type}
inductive Atom where
  | int | arg
  deriving DecidableEq
abbrev Bound := Option (List Atom)
def allows (I X : V → Prop) (b : Bound) (v : V) : Prop :=
  match b with
  | none => True
  | some xs => (.int ∈ xs ∧ I v) ∨ (.arg ∈ xs ∧ X v)

def merge (a b : Bound) : Bound := do return (← a) ++ (← b)

theorem union (I X : V → Prop) (a b : Bound) (v : V) :
    allows I X (merge a b) v ↔ allows I X a v ∨ allows I X b v := by
  cases a <;> cases b <;> simp [merge,allows] <;> grind

abbrev Heap (V : Type) := Cell → Option V
abbrev Env := Cell → Bound
def put (s : Heap V) (d : Cell) (x : V) : Heap V :=
  fun k => if k = d then some x else s k

def transfer (a : Env) (t : Cell → Target) (rhs : Bound) : Env :=
  fun k => match t k with
  | .must => rhs
  | .may => merge (a k) rhs
  | .disjoint => a k

inductive Run (I X : V → Prop) : Heap V → Env → Prop where
  | empty : Run I X (fun _ => none) (fun _ => some [])
  | write : Run I X s a → resolves t d → allows I X rhs x →
      Run I X (put s d x) (transfer a t rhs)
  | left {b : Env} : Run I X s a → Run I X s (fun k => merge (a k) (b k))
  | right {a : Env} : Run I X s b → Run I X s (fun k => merge (a k) (b k))

variable {I X : V → Prop}
theorem normal (r : Run I X s a) : ∀ k v, s k = some v → allows I X (a k) v := by
  induction r with
  | empty => simp
  | write prev dest rhs ih =>
    intro k v read
    simp only [put] at read
    unfold transfer
    split
    · rename_i eq
      rw [ite_eq_left ((dest k).1 eq)] at read
      cases read
      exact rhs
    · apply (union ..).mpr
      split at read
      · cases read
        exact Or.inr rhs
      · exact Or.inl (ih k v read)
    · rename_i eq
      rw [ite_eq_right ((dest k).2 eq)] at read
      exact ih k v read
  | left _ ih => exact fun k v h => (union ..).mpr (.inl (ih k v h))
  | right _ ih => exact fun k v h => (union ..).mpr (.inr (ih k v h))

theorem envelope (r : Run I X s a) (closed : ∀ k, a k ≠ none)
    (read : s k = some v) : I v ∨ X v := by
  have h := normal r k v read
  cases eq : a k with
  | none => exact False.elim (closed _ eq)
  | some xs =>
    rw [eq] at h
    exact h.imp And.right And.right

def exactKey (d : Cell) : Cell → HashFetch.Target :=
  fun k => if k = d then .must else .disjoint

theorem precise (d : Cell) : resolves (exactKey d) d := by
  intro k
  by_cases h : k = d <;> simp [exactKey,h]

theorem other (r : Run I X s a) (xok : X x)
    (read : put s d x d = some v) : X v := by
  have run := Run.write (rhs := some [.arg]) r (precise d) (x := x) (by simp [allows,xok])
  simpa [transfer,exactKey,allows] using normal run d v read

theorem conditional (r : Run I X s a) (xok : X x) (two : I z) (truth : V → Bool)
    (read : put s d (if truth x then x else z) d = some v) : I v ∨ X v := by
  let b := transfer a (exactKey d) (some [.int])
  let c := transfer a (exactKey d) (some [.arg])
  have run : Run I X (put s d (if truth x then x else z))
      (fun k => merge (b k) (c k)) := by
    split
    · exact .right (.write r (precise d) (by simp [allows,xok]))
    · exact .left (.write r (precise d) (by simp [allows,two]))
  simpa [b,c,transfer,exactKey,merge,allows] using normal run d v read

theorem restrictEnvelope (initial : s k = some i) (outside : ¬X i)
    (otherKey : k ≠ d) (x : V) :
    ¬(∀ j v, put s d x j = some v → X v) := by
  intro h
  exact outside (h k i (by simp [put,otherKey,initial]))

end ParamFetch

namespace ParamFetch
def infer (key : HashFetch.Cell) (rhs : Bound) :=
  transfer (fun _ => some []) (exactKey key) rhs key

def signatures : List (String × Bound) :=
  [("conditional", infer (0,"v") (merge (some [.int]) (some [.arg]))),
   ("other", infer (0,"v") (some [.arg]))]

theorem outputs : signatures =
    [("conditional",some [.int,.arg]),("other",some [.arg])] := by decide

def render (b : Bound) : Option String :=
  match b with
  | some [.int,.arg] => some "(::Integer | X)"
  | some [.arg] => some "X"
  | _ => none
end ParamFetch

def main : IO Unit := do
  IO.println "class KeyProbe"
  for (name,b) in ParamFetch.signatures do
    let some ty := ParamFetch.render b | throw (IO.userError name)
    IO.println s!"  def {name}: [X] (X) -> {ty}"
  IO.println "end"

namespace ParamFetch
variable {V : Type} {I X : V → Prop}
inductive Body (I X : V → Prop) (x : V) : String → V → Prop where
  | conditional {s : Heap V} {a : Env} {v z : V} {truth : V → Bool} :
    Run I X s a → I z →
    put s (0,"v") (if truth x then x else z) (0,"v") = some v →
    Body I X x "conditional" v
  | other {s : Heap V} {a : Env} {v : V} :
    Run I X s a → put s (0,"v") x (0,"v") = some v →
    Body I X x "other" v

def denotes (I X : V → Prop) (str : String) (v : V) :=
  (str = "(::Integer | X)" ∧ (I v ∨ X v)) ∨ (str = "X" ∧ X v)

theorem generated (input : X x) (run : Body I X x name v)
    (member : (name,b) ∈ signatures) (out : render b = some str) :
    denotes I X str v := by
  rw [outputs] at member
  cases run with
  | conditional h z read =>
    simp at member
    subst b
    cases out
    exact .inl ⟨rfl,conditional h input z _ read⟩
  | other h read =>
    simp at member
    subst b
    cases out
    exact .inr ⟨rfl,other h input read⟩
end ParamFetch
