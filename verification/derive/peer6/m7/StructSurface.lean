import StructState
open StructRead StructState
namespace StructSurface

structure Surface where
  fields : List String
  types : List String
  readers : List (String × String)
  setters : List (String × String × String)
  branches : List (String × List (String × String))
  deriving Lean.FromJson

def nullable (t : String) := t ++ "?"
def forms := ["new-pos","new-key","[]-pos","[]-key"]
def check (s : Surface) :=
  let args := s.fields.zip s.types
  decide s.fields.Nodup && s.fields.length == s.types.length &&
    s.readers == args.map (fun (n,t) => (n,nullable t)) &&
    s.setters == args.map (fun (n,t) => (n,t,t)) &&
    s.branches == forms.map (fun f => (f,args))

theorem compatible (ok : check s = true) (member : (name,ty) ∈ s.readers) :
    ∃ t, ty = nullable t ∧ (name,t) ∈ s.fields.zip s.types ∧
      (name,t,t) ∈ s.setters ∧ ∀ f ∈ forms, (f,s.fields.zip s.types) ∈ s.branches := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
  rw [ok.1.1.2] at member
  obtain ⟨⟨n,t⟩,h,eq⟩ := List.mem_map.mp member
  cases eq
  refine ⟨t,rfl,h,?_,?_⟩
  · rw [ok.1.2]
    exact List.mem_map.mpr ⟨_,h,rfl⟩
  · intro f hf
    rw [ok.2]
    exact List.mem_map.mpr ⟨_,hf,rfl⟩

variable {α : Type} {has : String → α → Prop}
theorem safe (ok : check s = true) (member : (name,ty) ∈ s.readers)
    (bind : Bind has nilVal s.types args xs)
    (writes : Writes (May has nilVal) s.types xs ys)
    (read : ReadByName name s.fields ys v) :
    ∃ t, ty = nullable t ∧ (v = nilVal ∨ has t v) := by
  obtain ⟨t,eq,decl,_⟩ := compatible ok member
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact ⟨t,eq,optional bind writes ok.1.1.1.1 decl read⟩
#print axioms compatible
#print axioms safe
end StructSurface

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List StructSurface.Surface))
  IO.println (Lean.toJson (cases.map StructSurface.check)).compress
