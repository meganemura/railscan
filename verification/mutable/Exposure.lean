import Contents
namespace Mutable.Interval.Poll
open Observer

-- A poll may occur after the assignment but before the read. The
-- callback may fire any finite number of times, including zero.
def separate (q : Probe) (k : Nat) (nodes : List Node) :=
  nodes.all fun t => !exit q t || decide (target k t ≠ ref t q.readB)

def atRead (q : Probe) (k w : Nat) (t : Node) (a : Heap) (calls : Nat) :=
  let b := ref t q.readB
  let xs := applyEdit (a b) (.splice 0 w [.fresh true])
  if target k t = b then batch (List.replicate calls (.push .outside)) xs else xs

def StableAt (q : Probe) (k w : Nat) :=
  ∀ t a, Exec q k t a → exit q t = true →
    ∀ calls, let xs := atRead q k w t a calls
             xs ≠ [] ∧ ∀ x ∈ xs, x = Tag.token

theorem exitsAgree {q k t} (r : Actual q k t) :
    exit q (project q t) = exit q t := by
  have := steps r
  simp only [exit,sizeProj,show cap q q.source = 21 by simp [cap]]
  change decide (t.pc = 0 ∧ t.i = min (len t q.source) 21) = _
  apply Bool.eq_iff_iff.mpr
  simp only [decide_eq_true_eq]
  omega

theorem exposure {q k nodes} (small : q.threshold < 21) (size : q.size < 21)
    (order : ordered q k (seeded q) nodes = true)
    (complete : classify q k nodes none = true)
    (evidence : minimum q nodes = none → unboundedAt q k nodes = true)
    (w : Nat) :
    (classify q k nodes (some w) && separate q k nodes) = true ↔ StableAt q k w := by
  rw [Bool.and_eq_true_iff,exactGate small size order complete evidence]
  constructor
  · rintro ⟨safe,sep⟩ t a e done calls
    have run := (contents e).1
    have h := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp complete).1).1
    have good := List.all_eq_true.mp sep _ (inside h (refine small size run))
    have disjoint : target k t ≠ ref t q.readB := by
      simp only [exitsAgree run,done,Bool.not_true,Bool.false_or,decide_eq_true_eq] at good
      exact good
    simpa [atRead,disjoint] using safe t a e done
  · intro safe
    constructor
    · intro t a e done
      simpa [atRead,batch] using safe t a e done 0
    · apply List.all_eq_true.mpr
      intro s mem
      obtain ⟨t,r,rfl⟩ := onto small size order s mem
      rw [exitsAgree r]
      cases done : exit q t with
      | false => rfl
      | true =>
        simp only [Bool.not_true,Bool.false_or,decide_eq_true_eq]
        change target k t ≠ ref t q.readB
        intro eq
        obtain ⟨a,e⟩ := realize r
        have bad : Tag.external ∈ atRead q k w t a 1 := by simp only [atRead,eq,ite_true,pushes]; simp
        have wrong := (safe t a e done 1).2 _ bad
        contradiction

#print axioms exposure
end Mutable.Interval.Poll
