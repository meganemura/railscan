import Lean.Data.Json
namespace Named
structure Param where
  name : String
  optional : Bool
  ty : String
deriving DecidableEq, Lean.FromJson

structure Evidence where
  source : List Param
  decoded : List Param
deriving Lean.FromJson

def same (e : Evidence) : Prop :=
  (e.source.map Param.name).Nodup ∧ (e.decoded.map Param.name).Nodup ∧
  (∀ p ∈ e.source, p ∈ e.decoded) ∧ (∀ p ∈ e.decoded, p ∈ e.source)

instance (e : Evidence) : Decidable (same e) := by unfold same; infer_instance

-- No extra actual keys. An omitted optional uses its checked default.
def legal {V : Type} (fits : V → String → Prop) (ps : List Param) (supplied defaults : String → Option V) : Prop :=
  (∀ p ∈ ps, (∃ v, supplied p.name = some v ∧ fits v p.ty) ∨
    (supplied p.name = none ∧ p.optional = true ∧ ∃ v, defaults p.name = some v ∧ fits v p.ty)) ∧
  (∀ k t, supplied k = some t → ∃ p ∈ ps, p.name = k)

variable {V : Type} {fits : V → String → Prop}

theorem transfer {xs ys : List Param} (h : ∀ p, p ∈ xs ↔ p ∈ ys)
    {args defs} (ok : legal fits xs args defs) : legal fits ys args defs := by
  refine ⟨fun p hp => ok.1 p ((h p).mpr hp), ?_⟩
  intro k t hk
  obtain ⟨p,hp,he⟩ := ok.2 k t hk
  exact ⟨p,(h p).mp hp,he⟩

theorem preserve {e} (h : same e) (args defs) :
    legal fits e.source args defs ↔ legal fits e.decoded args defs :=
  ⟨transfer (fun p => ⟨h.2.2.1 p,h.2.2.2 p⟩),
   transfer (fun p => ⟨h.2.2.2 p,h.2.2.1 p⟩)⟩

theorem bound {ps args defs} (ok : legal fits ps args defs) {p} (hp : p ∈ ps) :
    ∃ v, (args p.name).orElse (fun _ => defs p.name) = some v ∧ fits v p.ty := by
  rcases ok.1 p hp with ⟨v,ha,hv⟩ | ⟨ha,_,v,hd,hv⟩
  · exact ⟨v, by simp [ha], hv⟩
  · exact ⟨v, by simp [ha,hd], hv⟩
end Named
#print axioms Named.preserve
#print axioms Named.bound

def main (args : List String) : IO Unit := do
  let input ← IO.FS.readFile args.head!
  let .ok rows := Lean.Json.parse input >>= Lean.fromJson? (α := List Named.Evidence)
    | throw (IO.userError "invalid evidence")
  unless rows.all (fun e => decide (Named.same e)) do
    throw (IO.userError "keyword mismatch")
