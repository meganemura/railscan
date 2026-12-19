import Lean.Data.Json
namespace Composite

structure Atom where
  kind : String
  source : String
  deriving Lean.FromJson

structure Row where
  key : String
  frozen : Bool
  keys : List Atom
  vals : List Atom
  available : List String
  deriving Lean.FromJson

def valid (live : List String) (a : Atom) (ty : String) :=
  a.kind == ty && (a.source == "" || live.contains a.source)

def check (r : Row) (d : String × String) :=
  r.key == d.1 && r.frozen && !r.vals.isEmpty &&
    if r.keys.isEmpty then
      d.2 == "::Array[::String]" && r.vals.all (fun a => valid r.available a "::String")
    else
      r.keys.length == r.vals.length &&
      r.keys.all (fun a => valid r.available a "::Symbol") &&
      ((d.2 == "::Hash[::Symbol, ::String]" && r.vals.all (fun a => valid r.available a "::String")) ||
       (d.2 == "::Hash[::Symbol, ::Symbol]" && r.vals.all (fun a => valid r.available a "::Symbol")))

def Supported (live : List String) (a : Atom) :=
  a.source = "" ∨ a.source ∈ live

theorem items {xs : List Atom} (ok : xs.all (fun a => valid live a ty) = true)
    (member : a ∈ xs) : a.kind = ty ∧ Supported live a := by
  simpa [valid,Supported] using List.all_eq_true.mp ok a member

def Schema (r : Row) (ty : String) :=
  (ty = "::Array[::String]" ∧ r.keys = [] ∧ ∀ a ∈ r.vals, a.kind = "::String" ∧ Supported r.available a) ∨
  (r.keys.length = r.vals.length ∧
   (∀ a ∈ r.keys, a.kind = "::Symbol" ∧ Supported r.available a) ∧
   ((ty = "::Hash[::Symbol, ::String]" ∧ ∀ a ∈ r.vals, a.kind = "::String" ∧ Supported r.available a) ∨
    (ty = "::Hash[::Symbol, ::Symbol]" ∧ ∀ a ∈ r.vals, a.kind = "::Symbol" ∧ Supported r.available a)))

theorem sound (h : check r d = true) : Schema r d.2 := by
  unfold check at h
  obtain ⟨_,h⟩ := Bool.and_eq_true_iff.mp h
  split at h
  · rename_i empty
    obtain ⟨eq,all⟩ := Bool.and_eq_true_iff.mp h
    exact .inl ⟨eq_of_beq eq,List.isEmpty_iff.mp empty,fun _ m => items all m⟩
  · obtain ⟨part,vs⟩ := Bool.and_eq_true_iff.mp h
    obtain ⟨len,ks⟩ := Bool.and_eq_true_iff.mp part
    refine .inr ⟨eq_of_beq len, fun _ m => items ks m, ?_⟩
    rcases Bool.or_eq_true_iff.mp vs with l | r
    · obtain ⟨eq,all⟩ := Bool.and_eq_true_iff.mp l
      exact .inl ⟨eq_of_beq eq,fun _ m => items all m⟩
    · obtain ⟨eq,all⟩ := Bool.and_eq_true_iff.mp r
      exact .inr ⟨eq_of_beq eq,fun _ m => items all m⟩
#print axioms sound
end Composite

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (Composite.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => Composite.check r d)).compress
