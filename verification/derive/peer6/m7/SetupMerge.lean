import PermitInputCore
namespace SetupMerge
open ClosedInput PermitInput

structure Contract where
  row : Row
  recordFields : List String
  controller : String
  result : String
  deriving Lean.FromJson

def check (c : Contract) :=
  PermitInput.check c.row &&
  (match c.row.route with | .firstRun => true | _ => false) &&
  c.recordFields == fields && c.controller == "::ActionController::Parameters" &&
  c.result == "::User"

def merged (xs : List Argument) :=
  Argument.mk "role" ":administrator" :: xs.filter (fun a => a.key != "role")

theorem mergeOK {input : List Argument} (ok : check c = true)
    (form : ∀ a ∈ input, a.key ∈ fields → a.atom = "::String")
    (scope : ∀ a ∈ xs, a ∈ input ∧ a.key ∈ fields) :
    ∀ a ∈ merged xs, supported c.row.site a := by
  simp only [check,Bool.and_eq_true] at ok
  have route : c.row.route = .firstRun := by
    have h := ok.1.1.1.2
    cases he : c.row.route <;> simp_all
  exact permitted ok.1.1.1.1 route form (.merge (.permit scope))

theorem literal (ok : check c = true) :
    ∀ a ∈ merged (fields.map fun k => Argument.mk k "::String"), supported c.row.site a := by
  apply mergeOK (input := fields.map fun k => Argument.mk k "::String") ok
  · intro a h _
    obtain ⟨_,_,rfl⟩ := List.mem_map.mp h
    rfl
  · intro a h
    refine ⟨h,?_⟩
    obtain ⟨_,hk,rfl⟩ := List.mem_map.mp h
    exact hk
#print axioms mergeOK
#print axioms literal
end SetupMerge
open Lean

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List SetupMerge.Contract)
    | throw (IO.userError "bad setup")
  IO.println (toJson (rows.map SetupMerge.check)).compress
