import CacheEvidence
namespace CacheSequence
open SearchExit RelationPath OwnerEffects CacheEvidence

variable {S : Type} {send : Send S Result} {q : S → Result}

inductive Fetch (send : Send S Result) (q : S → Result) :
    Option Result → Result → Option Result → Prop where
  | hit : Fetch send q (some v) v (some v)
  | miss : Exit send q .perform v → Fetch send q none v (some v)

theorem transition (read : Fetch send q state v next) :
    Event send q state next ∧ next = some v ∧
    NormalUnion.Exit Option.isSome (· = state)
      (fun _ y => ∃ w, y = some w ∧ Exit send q .perform w) (some v) := by
  cases read with
  | hit => exact ⟨.preserve,rfl,.keep rfl rfl⟩
  | miss e => exact ⟨.fill e,rfl,.assign rfl rfl ⟨_,rfl,e⟩⟩

inductive Calls (send : Send S Result) (q : S → Result) :
    Option Result → List Result → Option Result → Prop where
  | done : Calls send q x [] x
  | other : Event send q x y → Calls send q y vs z → Calls send q x vs z
  | read : Fetch send q x v y → Calls send q y vs z → Calls send q x (v::vs) z

theorem sequence {s : Scenario}
    (graph : respects s.nodes links s.taint = true)
    (output : ClosureFilter.accepted s.nodes orig s.actual = true)
    (member : row ts ∈ s.actual)
    (field : ("results","@results") ∈ links) (call : ("results","perform!") ∈ links)
    (api : Contracts send) (bang : Bang send q) (generated : emit f .results = some ts)
    (runs : Calls send q x vs z) (past : Trace send q n x) :
    (∀ v ∈ vs, rbs v ∈ ts) ∧ ∃ m, Trace send q m z := by
  induction runs generalizing n with
  | done => exact ⟨by simp,_,past⟩
  | other event _ ih => exact ih (.next past event)
  | read fetch _ ih =>
    obtain ⟨ev,_,run⟩ := transition fetch
    obtain ⟨rest,after⟩ := ih (.next past ev)
    refine ⟨?_,after⟩
    intro v hv
    rcases List.mem_cons.mp hv with rfl | mem
    · refine projected graph output member field call api bang generated
        ?_ ?_ run
      · intro _ _ eq; exact ⟨n,eq.symm ▸ past⟩
      · exact fun _ _ _ h => h
    · exact rest _ mem

#print axioms sequence
end CacheSequence
