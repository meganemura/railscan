import BreakUse
open Body EachFirst BreakUse
namespace BreakWrite

inductive Op where
  | store (key : String) (a : Atom)
  | opaque
  deriving Lean.FromJson

def after : Option Atom → Op → Option Atom
  | _, .opaque => none
  | prev, .store k a => if k == "@saved" then some a else prev

inductive Effect : Op → Map → Map → Prop
  | store : Effect (.store key a) m (write m key (value a))
  | havoc : Effect .opaque m n

inductive Effects : List Op → Map → Map → Prop
  | done : Effects [] m m
  | step : Effect op m mid → Effects rest mid n → Effects (op::rest) m n

def valid (m : Map) (known : Option Atom) :=
  ∀ a, known = some a → read m "@saved" = value a

theorem keep {k : String} (other : k ≠ "@saved") (m : Map) :
    (m.filter (fun x => x.1 != k)).lookup "@saved" = m.lookup "@saved" := by
  induction m with
  | nil => rfl
  | cons p xs ih =>
    obtain ⟨j,v⟩ := p
    by_cases h : j = k
    · subst j; simp [List.lookup,beq_eq_false_iff_ne.mpr (Ne.symm other),ih]
    · simp [List.lookup,h,ih]

theorem update (pre : valid m known) (event : Effect op m n) : valid n (after known op) := by
  intro a found
  cases event with
  | havoc => contradiction
  | @store k v heap =>
    simp only [after] at found
    split at found
    · rename_i eq
      have hk := beq_iff_eq.mp eq
      subst k
      cases found
      rfl
    · rename_i ne
      have other : k ≠ "@saved" := fun h => ne (beq_iff_eq.mpr h)
      have prior := pre a found
      simpa [Body.read,write,List.lookup,beq_eq_false_iff_ne.mpr (Ne.symm other),keep other] using prior

theorem sequence (pre : valid m known) (run : Effects ops m n) :
    valid n (ops.foldl after known) := by
  induction run generalizing known with
  | done => exact pre
  | step h _ ih => exact ih (update pre h)

theorem reread {w : World} (permit : w.permits "array" (.array (x::xs)) = true)
    (first : (stop w a (x::xs)).run s = (.ok v,u))
    (writes : Effects ops (write u.heap "@saved" v) finalHeap)
    (found : ops.foldl after (some a) = some b) :
    Matches (label b) (read finalHeap "@saved") := by
  rw [literalResult a s permit] at first
  cases first
  have init : valid (write s.heap "@saved" (value a)) (some a) := by
    intro c eq
    cases eq
    rfl
  rw [sequence init writes b found]
  exact atom b

#print axioms reread
end BreakWrite
open BreakWrite

structure History where
  start : Atom
  ops : List Op
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List History))
  IO.println (Lean.toJson (rows.map fun h => (h.ops.foldl after (some h.start)).map label)).compress

namespace BreakWrite
theorem snoc (run : Effects ops m n) (step : Effect op n u) :
    Effects (ops ++ [op]) m u := by
  induction run with
  | done => exact .step step .done
  | step e _ ih => exact .step e (ih step)

theorem possible (ops : List Op) (m : Map) : ∃ n, Effects ops m n := by
  induction ops generalizing m with
  | nil => exact ⟨_,.done⟩
  | cons op xs ih =>
    cases op with
    | «opaque» =>
      obtain ⟨n,h⟩ := ih m
      exact ⟨n,.step .havoc h⟩
    | store k a =>
      obtain ⟨n,h⟩ := ih (write m k (value a))
      exact ⟨n,.step .store h⟩

-- Every value is possible when the last relevant event is opaque.
theorem arbitrary (ops : List Op) (m : Map) (a : Atom) (v : V)
    (lost : ops.foldl after (some a) = none) :
    ∃ n, Effects ops m n ∧ read n "@saved" = v := by
  rw [← List.reverse_reverse ops] at lost ⊢
  generalize ops.reverse = rev at lost ⊢
  induction rev with
  | nil => contradiction
  | cons op ys ih =>
    rw [List.reverse_cons] at lost ⊢
    let xs := ys.reverse
    rw [List.foldl_append,List.foldl_cons,List.foldl_nil] at lost
    cases op with
    | «opaque» =>
      obtain ⟨n,h⟩ := possible xs m
      exact ⟨write n "@saved" v,snoc h .havoc,rfl⟩
    | store k b =>
      by_cases same : k = "@saved"
      · subst k; contradiction
      · simp only [after,beq_eq_false_iff_ne.mpr same,Bool.false_eq_true,ite_false] at lost
        obtain ⟨n,h,r⟩ := ih lost
        refine ⟨_,snoc h .store,?_⟩
        simpa [Body.read,write,List.lookup,beq_eq_false_iff_ne.mpr (Ne.symm same),keep same] using r

#print axioms arbitrary
end BreakWrite
