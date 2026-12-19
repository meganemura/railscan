import ConcernHosts
namespace AliasRead
open ConcernHosts

-- Addresses refer to attribute storage, not SQL ids or Ruby variables.
inductive Target where
  | exact (id : Nat)
  | possible (ids : List Nat)
  | unknown

def hits (t : Target) (i : Nat) : Bool :=
  match t with
  | .exact j => i == j
  | .possible js => js.contains i
  | .unknown => true

def certain (t : Target) (i : Nat) : Bool :=
  match t with
  | .exact j => i == j
  | .possible js => !js.isEmpty && js.all (· == i)
  | .unknown => false

structure Effect where
  target : Target
  nonnull : Bool

abbrev Heap := Nat → Option String
abbrev Bound := Nat → Bool
def safe (b : Bound) (s : Heap) := ∀ i, b i = true → s i ≠ none

def step (b : Bound) (e : Effect) : Bound := fun i =>
  if certain e.target i then e.nonnull
  else b i && (!hits e.target i || e.nonnull)

inductive Run : Heap → List Effect → Heap → Prop where
  | done : Run s [] s
  | write (j : Nat) (v : Option String) (cover : hits e.target j = true)
      (cast : e.nonnull = true → v ≠ none)
      (rest : Run (fun i => if i = j then v else s i) es last) :
      Run s (e :: es) last

theorem sound {s last : Heap} {es : List Effect} (r : Run s es last) :
    ∀ b, safe b s → safe (es.foldl step b) last := by
  induction r with
  | done => exact fun _ h => h
  | @write s es last e j v cover cast rest ih =>
    intro b h
    apply ih (step b e)
    intro i hi
    by_cases eq : i = j
    · subst i
      simp [step,cover] at hi
      simp
      apply cast
      split at hi <;> simp_all
    · simp [eq]
      apply h
      have no : certain e.target i = false := by
        cases ht : e.target <;> simp [certain]
        · simp [hits,ht] at cover
          grind
        · simp [hits,ht] at cover
          intros
          exact ⟨j,cover,Ne.symm eq⟩
      simp [step,no] at hi
      exact hi.1

def render (b : Bound) (i : Nat) := if b i then "::String" else "::String?"

theorem normal (r : Run s es last) (h : safe b s) (i : Nat) :
    denotes (render (es.foldl step b) i) (last i) := by
  unfold render
  split
  · exact .inr ⟨rfl,sound r b h i (by assumption)⟩
  · exact .inl rfl
#print axioms normal
end AliasRead

open AliasRead
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "alias.json")) >>=
    Lean.fromJson? (α := List (String × String × Bool × Bool)))
  unless rows.length == 57 do throw (IO.userError "rows")
  for (_, mode, lost, restoredNil) in rows do
    let t := if mode == "find" then 1 else 0
    let start : Bound := fun _ => true
    let b := step start ⟨.exact t,false⟩
    let weak := step start ⟨.possible [0,1],false⟩
    unless b 0 == !lost && !weak 0 && weak 2 &&
        !(step start ⟨.unknown,false⟩ 2) &&
        !(step weak ⟨.possible [0,1],true⟩ 0) &&
        step weak ⟨.possible [0,0],true⟩ 0 &&
        step weak ⟨.exact 0,true⟩ 0 && !restoredNil do
      throw (IO.userError mode)
  IO.println "57 storage traces"
