import ScopeCore
open BoundRead
namespace TemplateArgs

structure Slot where
  key : String
  tags : List String
  deriving Lean.FromJson

structure Call where
  idx : Nat
  hosts : List Nat
  methodId : Nat
  actual : List Slot
  formal : List Slot
  required : List String
  signature : String
  deriving Lean.FromJson

def fits (actual formal : Slot) :=
  actual.key == formal.key && !actual.tags.isEmpty &&
  actual.tags.all (formal.tags.contains ·)

def arguments (c : Call) :=
  decide (c.actual.map Slot.key).Nodup &&
  c.required.all ((c.actual.map Slot.key).contains ·) &&
  c.actual.all fun a => c.formal.any (fits a)

def live (f : BoundRead.File) (c : Call) :=
  !c.hosts.isEmpty && arguments c &&
  match f.rows[c.idx]? with
  | none => false
  | some r =>
    match r.proj.query with
    | none => false
    | some q => q.methodId == c.methodId && c.hosts.all (q.hosts.contains ·) &&
      r.proj.candidate.branches == [c.signature] &&
      decide (f.decoded[c.idx]? = some r.proj.candidate) &&
      !(f.rows.any fun t => decide (r.proj.candidate = t.proj.baseline))

theorem admitted (ok : live f c = true) (arg : a ∈ c.actual) (value : v ∈ a.tags) :
    ∃ p ∈ c.formal, a.key = p.key ∧ v ∈ p.tags := by
  have args := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2
  obtain ⟨p,hp,yes⟩ := List.any_eq_true.mp
    (List.all_eq_true.mp (Bool.and_eq_true_iff.mp args).2 a arg)
  simp only [fits,Bool.and_eq_true,beq_iff_eq] at yes
  exact ⟨p,hp,yes.1.1,List.contains_iff_mem.mp (List.all_eq_true.mp yes.2 v value)⟩

theorem supplied (ok : live f c = true) (needed : k ∈ c.required) :
    ∃ a ∈ c.actual, a.key = k := by
  have args := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2
  have all := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp args).1).2
  exact List.mem_map.mp (List.contains_iff_mem.mp (List.all_eq_true.mp all k needed))

#print axioms admitted
#print axioms supplied
end TemplateArgs

def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (System.FilePath.mk (args.drop i).head!)
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := BoundRead.File))
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let xs ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := List TemplateArgs.Call))
  if !ScopeRead.validate f inv then throw (IO.userError "invalid scope")
  IO.println (Lean.toJson (xs.map (TemplateArgs.live f))).compress
