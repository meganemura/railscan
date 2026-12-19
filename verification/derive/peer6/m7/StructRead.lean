import Lean.Data.Json
namespace StructRead
structure Cert where
  fields : List String
  arguments : List String
  readers : List (String × String)
  closed : Bool
  stable : Bool
  deriving Lean.FromJson

def check (c : Cert) :=
  c.closed && c.stable && decide c.fields.Nodup &&
  c.fields.length == c.arguments.length &&
  c.readers == c.fields.zip c.arguments

inductive Typed (has : String → α → Prop) : List String → List α → Prop where
  | done : Typed has [] []
  | cons : has t v → Typed has ts vs → Typed has (t::ts) (v::vs)

-- ReadByName models a normal reader on the ordered field storage.
inductive ReadByName (name : String) : List String → List α → α → Prop where
  | here : ReadByName name (name::fs) (v::vs) v
  | next : name ≠ f → ReadByName name fs vs x → ReadByName name (f::fs) (v::vs) x

theorem project (h : Typed has ts vs) (read : ReadByName name fs vs x)
    (unique : fs.Nodup) (decl : (name,t) ∈ fs.zip ts) : has t x := by
  induction read generalizing ts with
  | here =>
    cases h with
    | cons entry _ =>
      simp only [List.zip_cons_cons,List.mem_cons,Prod.mk.injEq] at decl
      rcases decl with ⟨_,rfl⟩ | tail
      · exact entry
      · exact ((List.nodup_cons.mp unique).1 (List.of_mem_zip tail).1).elim
  | next ne _ ih =>
    cases h with
    | cons _ rest =>
      simp only [List.zip_cons_cons,List.mem_cons,Prod.mk.injEq] at decl
      exact ih rest (List.nodup_cons.mp unique).2 (decl.resolve_left fun eq => ne eq.1)

theorem checked {α : Type} {args storage : List α} {v : α} (has : String → α → Prop)
    (ok : check c = true) (origin : c.closed = true → Typed has c.arguments args)
    (frame : c.stable = true → storage = args)
    (decl : (name,t) ∈ c.readers) (read : ReadByName name c.fields storage v) :
    has t v := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
  rw [ok.2] at decl
  rw [frame ok.1.1.1.2] at read
  exact project (origin ok.1.1.1.1) read ok.1.1.2 decl
#print axioms checked
end StructRead

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List StructRead.Cert))
  IO.println (Lean.toJson (cases.map StructRead.check)).compress
