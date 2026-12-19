import ScopedForward
open ScopedForward
namespace MacroReturn
inductive Result (α : Type) where
  | indifferent (map : α)
  | sequence (xs : List (Result α))
  | string (s : String)
  | other (v : α)

inductive Returns {α : Type} : String → Result α → Prop where
  | enumMap : Returns "enum" (.indifferent h)
  | types (xs : List String) : Returns "delegated_type" (.sequence (xs.map Result.string))

def infer (kind : String) : Option String :=
  if kind == "enum" then some "::ActiveSupport::HashWithIndifferentAccess"
  else if kind == "delegated_type" then some "::Array[::String]"
  else none

def matchesTy {α : Type} (ty : String) (v : Result α) :=
  (ty = "::ActiveSupport::HashWithIndifferentAccess" ∧ ∃ h, v = .indifferent h) ∨
  (ty = "::Array[::String]" ∧ ∃ xs, v = .sequence xs ∧ ∀ x ∈ xs, ∃ s, x = .string s)

theorem direct (ok : infer kind = some ty) (run : Returns kind v) : matchesTy ty v := by
  cases run with
  | enumMap => cases ok; exact Or.inl ⟨rfl,_,rfl⟩
  | types xs =>
    cases ok
    refine Or.inr ⟨rfl,_,rfl,?_⟩
    intro x hx
    obtain ⟨s,_,rfl⟩ := List.mem_map.mp hx
    exact ⟨s,rfl⟩

structure Row where
  kind : String
  proof : Cert
  deriving Lean.FromJson

def checkRow (r : Row) := check r.proof && infer r.kind == some r.proof.expected

theorem forwarded {α S A : Type} {s t : S} {a : A} {v : Result α} {enter leave : S → S → Prop} {call : Dispatch S A (Result α)}
    (ok : checkRow r = true)
    (origin : ∀ s a v t, call r.proof.target s a v t → Returns r.kind v)
    (run : Normal call enter leave r.proof.resolved s a v t) :
    matchesTy r.proof.decoded v := by
  simp only [checkRow,Bool.and_eq_true,beq_iff_eq] at ok
  exact sound call (fun _ _ _ => True) (fun ty _ x => matchesTy ty x)
    ok.1 (fun _ _ _ _ _ _ h => direct ok.2 (origin _ _ _ _ h))
    (fun _ _ _ _ h => h) (fun _ _ _ _ h => h) trivial run
#print axioms forwarded
end MacroReturn

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List MacroReturn.Row))
  IO.println (Lean.toJson (cases.map MacroReturn.checkRow)).compress
