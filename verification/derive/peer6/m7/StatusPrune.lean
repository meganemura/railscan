import StatusClosureCore
open StatusClosure StatusExact
namespace StatusPrune

def prune (b : Bundle) (g : List Node) (keep : List String) :=
  keep.filter fun k => g.any fun n => n.key == k && localOK b g keep n

def iterate (b : Bundle) (g : List Node) (start : List String) : Nat → List String
  | 0 => start
  | fuel+1 => prune b g (iterate b g start fuel)

theorem mono (inc : a ⊆ z) (h : localOK b g a n = true) :
    localOK b g z n = true := by
  unfold localOK at *
  cases hd : n.direct <;> simp only [hd,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at *
  · exact ⟨h.1,fun key hk => ⟨inc (h.2 key hk).1,(h.2 key hk).2⟩⟩
  · exact h

theorem maximal (sub : keep ⊆ start) (ok : closed b g keep = true) (fuel : Nat) :
    keep ⊆ iterate b g start fuel := by
  induction fuel with
  | zero => exact sub
  | succ fuel ih =>
    intro k hk
    apply List.mem_filter.mpr
    obtain ⟨n,mem,valid⟩ := List.any_eq_true.mp (List.all_eq_true.mp ok k hk)
    simp only [Bool.and_eq_true] at valid
    exact ⟨ih hk,List.any_eq_true.mpr ⟨n,mem,by simp only [Bool.and_eq_true]; exact ⟨valid.1,mono ih valid.2⟩⟩⟩

theorem shrinks (b : Bundle) (g : List Node) (start : List String) (fuel : Nat) :
    iterate b g start fuel ⊆ start := by
  induction fuel with
  | zero => exact fun _ h => h
  | succ fuel ih => exact fun _ h => ih (List.mem_filter.mp h).1

def certify (b : Bundle) (g : List Node) (start : List String) (fuel : Nat) :=
  let kept := iterate b g start fuel
  if closed b g kept then some kept else none

theorem greatest (h : certify b g start fuel = some kept) :
    kept ⊆ start ∧ closed b g kept = true ∧
    ∀ alt, alt ⊆ start → closed b g alt = true → alt ⊆ kept := by
  unfold certify at h
  dsimp only at h
  split at h
  · cases h
    exact ⟨shrinks ..,by assumption,fun _ sub ok => maximal sub ok fuel⟩
  · contradiction
#print axioms greatest
end StatusPrune

namespace StatusPrune
theorem measure (b : Bundle) (g : List Node) (start : List String) (fuel : Nat) :
    closed b g (iterate b g start fuel) = true ∨
    (iterate b g start fuel).length + fuel ≤ start.length := by
  induction fuel with
  | zero => exact Or.inr (by simp [iterate])
  | succ fuel ih =>
    let now := iterate b g start fuel
    by_cases h : closed b g now = true
    · have eq : prune b g now = now := List.filter_eq_self.mpr (List.all_eq_true.mp h)
      exact Or.inl (show closed b g (prune b g now) = true by rw [eq]; exact h)
    · have lt : (prune b g now).length < now.length := by
        apply Nat.lt_of_le_of_ne (List.length_filter_le _ _)
        intro eq
        exact h (List.all_eq_true.mpr (List.length_filter_eq_length_iff.mp eq))
      have le : now.length + fuel ≤ start.length := ih.resolve_left h
      right
      change (prune b g now).length + (fuel + 1) ≤ start.length
      omega

theorem total (b : Bundle) (g : List Node) (start : List String) :
    certify b g start (start.length+1) = some (iterate b g start (start.length+1)) := by
  have h := (measure b g start (start.length+1)).resolve_right (by omega)
  simp [certify,h]

#print axioms total
end StatusPrune

namespace StatusPrune
open GeneratedStatus StatusCaller

-- A closed cycle alone has no witness of a finite return. A positive
-- certificate also needs a finite path to a verified base case.
def witness (b : Bundle) (g : List Node) (keep : List String) : Nat → Node → Bool
  | 0, _ => false
  | fuel+1, n =>
    keep.contains n.key && match n.direct with
      | some i => b.uses[i]?.any fun u => linked b u && u.result == n.result
      | none => g.any fun c => n.edges.contains c.key && witness b g keep fuel c

theorem hasReturn (valid : witness b g keep fuel n = true) : Trace b g n (some true) := by
  induction fuel generalizing n with
  | zero => simp [witness] at valid
  | succ fuel ih =>
    cases hd : n.direct with
    | none =>
      simp only [witness,hd,Bool.and_eq_true,List.any_eq_true,List.contains_iff_mem] at valid
      obtain ⟨_,c,mem,edge,hc⟩ := valid
      exact .branch hd edge mem (ih hc)
    | some i =>
      cases hi : b.uses[i]? with
      | none => simp [witness,hd,hi] at valid
      | some u =>
        simp only [witness,hd,hi,Option.any_some,Bool.and_eq_true] at valid
        obtain ⟨_,c,hc,p⟩ := atSite valid.2.1
        have yes : ∀ r, Run r (some true) := fun r => complete r _ trivial
        exact .source hd hi hc (.tail (yes _))
#print axioms hasReturn
theorem finitePath (unq : unique g = true) (ok : closed b g keep = true)
    (run : Trace b g n x) (mem : n ∈ g) (live : n.key ∈ keep) :
    ∃ fuel, witness b g keep fuel n = true := by
  have atNode : ∀ m ∈ g, m.key ∈ keep → localOK b g keep m = true := by
    intro m hm hk
    obtain ⟨z,hz,test⟩ := List.any_eq_true.mp (List.all_eq_true.mp ok m.key hk)
    simp only [Bool.and_eq_true,beq_iff_eq] at test
    have eq := same unq hz hm test.1
    subst z
    exact test.2
  induction run with
  | source hd hi hc path =>
    have h := atNode _ mem live
    refine ⟨1,?_⟩
    simp only [localOK,hd,Bool.and_eq_true] at h
    simp only [witness,hd,Bool.and_eq_true,List.contains_iff_mem]
    exact ⟨live,h.2⟩
  | @branch n child x hd edge member _ ih =>
    have h := atNode _ mem live
    simp only [localOK,hd,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at h
    obtain ⟨fuel,hf⟩ := ih member (h.2 child.key edge).1
    refine ⟨fuel+1,?_⟩
    simp only [witness,hd,Bool.and_eq_true,List.contains_iff_mem,List.any_eq_true]
    exact ⟨live,child,member,edge,hf⟩

#print axioms finitePath
end StatusPrune

open StatusPrune
def cycleA : Node := ⟨"A","true?",none,["B"]⟩
def cycleB : Node := ⟨"B","true?",none,["A"]⟩
theorem noCycleExit (b : Bundle) (fuel : Nat) :
    witness b [cycleA,cycleB] ["A","B"] fuel cycleA = false ∧
    witness b [cycleA,cycleB] ["A","B"] fuel cycleB = false := by
  induction fuel with
  | zero => exact ⟨rfl,rfl⟩
  | succ f ih =>
    simp [witness,cycleA,cycleB] at *
    exact ih.symm

def main (args : List String) : IO Unit := do
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Bundle))
  let g ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Node))
  let live := g.map Node.key
  unless closed b [cycleA,cycleB] ["A","B"] && unique g && g.length == 11 &&
      closed b g live && g.all (witness b g live 12) do throw (IO.userError "graph")
  let mut losses := 0
  for i in [:2048] do
    let start := live.zipIdx.filterMap fun (k,j) => if i.testBit j then some k else none
    let some kept := certify b g start (start.length+1) | throw (IO.userError "fuel")
    unless g.all (fun n => !kept.contains n.key || witness b g kept 12 n) do
      throw (IO.userError "empty proof")
    if kept.length < start.length then losses := losses+1
  IO.println losses
