import RoleState
import DelegateJoin
namespace RoleFlow
open RoleState DelegateJoin
abbrev Obj := Option (String × Nat)
abbrev Heap := Nat → Obj
def kind (x : Obj) := x.map Prod.fst

def Valid (ts : List String) (h : Heap) := ∀ k, fits ts (h k)
def store (h : Heap) (k : Nat) (v : Obj) : Heap :=
  fun i => if k = i then v else h i

inductive Event (classes : List String) (model : String → Option String) :
    Heap → Heap → Prop
  | press {c t} (h k id) : c ∈ classes → Build model c t →
      Event classes model h (store h k (some (t,id)))
  | history (h src dest) : Event classes model h (store h dest (h src))
  | revise (h k v) : CopyTap (h k) v → Event classes model h (store h k v)
  | clear (h k) : Event classes model h (store h k none)
  | skip (h) : Event classes model h h

theorem stored {ts h v} (valid : Valid ts h) (ok : fits ts v) (k) :
    Valid ts (store h k v) := by
  intro i
  unfold store
  split
  · exact ok
  · exact valid i

theorem preserve {cs m h u} (valid : Valid (cs.filterMap m) h) (e : Event cs m h u) :
    Valid (cs.filterMap m) u := by
  cases e with
  | @press c t _ k id mem build => exact stored (v := some (t,id)) valid (join build mem) k
  | history _ src dest => exact stored valid (valid src) dest
  | revise _ k _ cp => exact stored valid (copy cp (valid k)) k
  | clear _ k => exact stored (v := none) valid True.intro k
  | skip => exact valid

inductive Reach (cs : List String) (m : String → Option String) : Heap → Heap → Prop
  | start h : Reach cs m h h
  | more {h u v} : Reach cs m h u → Event cs m u v → Reach cs m h v

theorem normal {cs m h u} (start : Valid (cs.filterMap m) h) (run : Reach cs m h u)
    (k : Nat) (id : Option Int) : Good (cs.filterMap m) ⟨kind (u k),kind (u k),id⟩ := by
  have hu : Valid (cs.filterMap m) u := by
    induction run with
    | start => exact start
    | more _ event ih => exact preserve ih event
  have covered : Member (cs.filterMap m) (kind (u k)) := by
    have hfit := hu k
    cases eq : u k with
    | none => simp [Member,kind]
    | some p =>
      rw [eq] at hfit
      intro c hc
      have eqc : p.1 = c := by simpa [kind] using hc
      rw [← eqc]
      exact hfit
  exact ⟨⟨covered,covered⟩,fun _ eq => eq⟩
#print axioms normal

theorem bridge {cs m h u ts} {s : State} (start : Valid (cs.filterMap m) h)
    (run : Reach cs m h u) (subset : cs.filterMap m ⊆ ts)
    (key : Nat) (binding : s.target = kind (u key))
    (disc : Member ts s.discriminator) (aligned : Aligned s) : Good ts s := by
  have post := normal start run key s.foreignId
  refine ⟨⟨disc,?_⟩,aligned⟩
  intro c eq
  exact subset (post.1.2 c (binding.symm.trans eq))
#print axioms bridge
end RoleFlow
