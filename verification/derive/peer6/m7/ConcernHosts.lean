import Lean
namespace ConcernHosts
structure Host where
  owner : String
  field : String
  table : String
  path : String
  sha : String
  line : Nat
  required : Bool
  deriving Lean.FromJson, DecidableEq

inductive Phase where
  | openState | initialized | persisted
  deriving DecidableEq

def strong (h : Host) (p : Phase) :=
  (p == .persisted && h.required) || (p == .initialized && h.field == "token")

def emit (h : Host) (p : Phase) := if strong h p then "::String" else "::String?"

-- A partial record with an absent column may raise on read.
inductive Read (h : Host) : Phase → Option String → Prop where
  | early : Read h .openState v
  | kept : Read h .initialized (some t)
  | assigned : (fresh || available) = true → Read h .initialized (some generated)
  | skipped : h.field ≠ "token" → Read h .initialized none
  | saved : (h.required = true → v ≠ none) → Read h .persisted v

def denotes (ty : String) (v : Option String) :=
  ty = "::String?" ∨ (ty = "::String" ∧ v ≠ none)

theorem normal (r : Read h p v) : denotes (emit h p) v := by
  cases r <;> simp_all [denotes,emit,strong] <;> grind

def validate (accept : String → Bool) (v : Option String) :=
  accept (v.getD "")

theorem reread {accept : String → Bool} {first second : Option String} (rejectEmpty : accept "" = false)
    (hit : validate accept first = true)
    (preserve : first ≠ none → second ≠ none) : second ≠ none := by
  apply preserve
  intro no
  simp [no,validate,rejectEmpty] at hit

theorem nonemptyCriterion (accept : String → Bool) :
    (∀ v, validate accept v = true → v ≠ none) ↔ accept "" = false := by
  constructor
  · intro h
    cases eq : accept "" with
    | false => rfl
    | true => exact False.elim (h none eq rfl)
  · exact fun nope _ hit => reread nope hit id

#print axioms normal
#print axioms reread
#print axioms nonemptyCriterion
end ConcernHosts

namespace ConcernHosts

-- Only completed, enabled callbacks carry the strong postcondition.
def init (prior : Option String) (generated : String) :=
  prior.orElse (fun _ => some generated)

theorem initialized (ok : (fresh || available) = true) :
    Read h .initialized (init prior generated) := by
  cases prior with
  | none => exact .assigned ok
  | some t => exact .kept

def project (hs : List Host) (p : Phase) :=
  hs.map fun h => (h.owner,h.field,emit h p)

theorem justified (m : (owner,name,ty) ∈ project hs p) :
    ∃ h ∈ hs, h.owner = owner ∧ h.field = name ∧ ∀ v, Read h p v → denotes ty v := by
  obtain ⟨h,mem,eq⟩ := List.mem_map.mp m
  cases eq
  exact ⟨h,mem,rfl,rfl,fun _ r => normal r⟩
#print axioms initialized
#print axioms justified
end ConcernHosts

open ConcernHosts
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let hs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "hosts.json")) >>= Lean.fromJson? (α := List Host))
  unless hs.length == 21 && decide (hs.map (fun h => (h.owner,h.field))).Nodup &&
    (hs.filter (fun h => h.field == "token" && h.required)).length == 19 &&
    (hs.filter (fun h => h.field == "username")).length == 2 do throw (IO.userError "hosts")
  for (label,p) in [("open",Phase.openState),("initialized",.initialized),("persisted",.persisted)] do
    let mut text := ""
    for (owner,name,ty) in project hs p do
      text := text ++ s!"class ::{owner}\n  def {name}: () -> {ty}\nend\n"
    IO.FS.writeFile (dir ++ label ++ "_hosts.rbs") text
