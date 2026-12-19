import ExitContract
import FactoryInputs
open Body ExitContract
namespace UnitConstant
structure Row where
  key : String
  kind : String
  raw : String
  deriving Lean.FromJson

def result (k : String) : Option String :=
  if k ∈ ["second","seconds","minute","minutes","hour","hours","day","days"] then
    some "::ActiveSupport::Duration"
  else if k ∈ ["kilobyte","kilobytes"] then some "::Integer" else none

def check (r : Row) (decoded : String × String) :=
  r.key == decoded.1 && (decimal r.raw).isSome && result r.kind == some decoded.2

def Public (w : World) (site : String) (r : Row) (sem : String → V → Prop) :=
  ∀ i ty heap v post, result r.kind = some ty →
    w.send site (.num i) [] heap = some (.ok v,post) → sem ty v

theorem sound {r : Row} {w : World} {site : String} {sem : String → V → Prop}
    (ok : check r decoded = true) (api : Public w site r sem) :
    r.key = decoded.1 ∧ ∀ fuel s,
      Bound w fuel (Terminal.direct site (.node "int" r.raw []) []) s (sem decoded.2) := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.1.1,?_⟩
  intro fuel s
  obtain ⟨i,hi⟩ := Option.isSome_iff_exists.mp ok.1.2
  match fuel with
  | 0 | 1 => intro v t h; cases h.1
  | 2 =>
    apply callBound
    · intro v t h; cases h
    · intro recv argv u h; cases h
  | n+3 =>
    have ev : (eval w (n+1) (.node "int" r.raw [])).run s = (.ok (.num i),s) := by
      change ((do
        let some j := decimal r.raw | throw .unknown
        return .num j : M V).run s) = _
      rw [hi]
      rfl
    have args : (Terminal.inputs w (n+1) (.node "int" r.raw []) []).run s =
        (.ok (.num i, []),s) := by
      unfold Terminal.inputs
      rw [FactoryInputs.bindStep,ev]
      rfl
    apply callBound
    · intro v t h; rw [args] at h; cases h
    · intro recv argv u h
      rw [args] at h
      cases h
      exact fun v post => api i _ _ v post ok.2
#print axioms sound
end UnitConstant

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (UnitConstant.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => UnitConstant.check r d)).compress
