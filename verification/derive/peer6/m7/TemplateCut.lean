import SatCore
namespace TemplateCut

structure Template where
  calls : List Nat
  parents : List Nat
  deriving Lean.FromJson

def edges (t : Template) (idx : Nat) : List Saturation.Rule :=
  t.parents.map fun p => ⟨p,[idx],true⟩

def seed (removed : List Nat) (t : Template) (idx : Nat) : List Saturation.Rule :=
  if t.calls.any (removed.contains ·) then [⟨idx,[],true⟩] else []

def rules (ts : List Template) (removed : List Nat) :=
  ts.zipIdx.flatMap fun (t,i) => seed removed t i ++ edges t i

theorem direct (ok : Saturation.validate (rules ts removed) trace = true)
    (site : (t,i) ∈ ts.zipIdx) (called : m ∈ t.calls) (lost : m ∈ removed) :
    i ∈ trace := by
  apply (Saturation.traceExact ok).mpr
  intro P closed
  have yes : t.calls.any (removed.contains ·) = true :=
    List.any_eq_true.mpr ⟨m,called,List.contains_iff_mem.mpr lost⟩
  have h : (⟨i,[],true⟩ : Saturation.Rule) ∈ rules ts removed :=
    List.mem_flatMap.mpr ⟨(t,i),site,by simp only [seed,yes,ite_true]; simp⟩
  exact closed _ h rfl (by simp)

theorem parent (ok : Saturation.validate (rules ts removed) trace = true)
    (site : (t,i) ∈ ts.zipIdx) (renders : p ∈ t.parents) (hit : i ∈ trace) :
    p ∈ trace := by
  apply (Saturation.traceExact ok).mpr
  intro P closed
  have h : (⟨p,[i],true⟩ : Saturation.Rule) ∈ rules ts removed :=
    List.mem_flatMap.mpr ⟨(t,i),site,List.mem_append_right _ (List.mem_map.mpr ⟨p,renders,rfl⟩)⟩
  apply closed _ h rfl
  intro j hj
  rw [List.mem_singleton.mp hj]
  exact (Saturation.traceExact ok).mp hit P closed

#print axioms direct
#print axioms parent
end TemplateCut

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (ts,cases) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List TemplateCut.Template × List (List Nat × List Nat)))
  IO.println (Lean.toJson (cases.map fun (removed,trace) =>
    Saturation.validate (TemplateCut.rules ts removed) trace)).compress
