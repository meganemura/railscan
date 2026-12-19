import Lean.Data.Json
namespace Ingress

structure Edge where
  src : Nat
  dst : Nat
  deriving Lean.FromJson

-- 1 flat form, 2 controller client, 3 requested audience.
def seed (i : Nat) : Option String :=
  match i with
  | 1 | 3 => some "::String?"
  | 2 => some "::Oauth::Client?"
  | _ => none

inductive Reaches (edges : List Edge) (seeded : Nat → α → Prop) : Nat → α → Prop
  | start : seeded i v → Reaches edges seeded i v
  | step : e ∈ edges → Reaches edges seeded e.src v → Reaches edges seeded e.dst v

-- Require every incoming edge to agree. Fuel exhaustion withholds the slot.
def check (edges : List Edge) : Nat → Nat → String → Bool
  | 0,_,_ => false
  | n+1,i,ty =>
    let incoming := edges.filter (fun e => e.dst == i)
    (match seed i with
    | some t => t == ty
    | none => !incoming.isEmpty) &&
    incoming.all fun e => check edges n e.src ty

theorem sound {seeded : Nat → α → Prop} {hasType : String → α → Prop}
    (source : ∀ i v, seeded i v → ∃ t, seed i = some t ∧ hasType t v)
    (path : Reaches edges seeded i v)
    (cert : check edges fuel i ty = true) : hasType ty v := by
  induction path generalizing fuel with
  | start h =>
    obtain ⟨t,hs,hv⟩ := source _ _ h
    cases fuel with
    | zero => cases cert
    | succ n =>
      simp [check,hs] at cert
      exact cert.1 ▸ hv
  | step mem _ ih =>
    cases fuel with
    | zero => cases cert
    | succ n =>
      simp only [check,Bool.and_eq_true] at cert
      exact ih (List.all_eq_true.mp cert.2 _
        (List.mem_filter.mpr ⟨mem,by simp⟩))

def candidates (es : List Edge) :=
  (es.map (·.dst)).eraseDups.filterMap fun i =>
    ["::String?","::Oauth::Client?"].find? (check es 8 i) |>.map (i,·)
#print axioms sound
end Ingress

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let es ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Ingress.Edge))
  IO.println (Lean.toJson (Ingress.candidates es)).compress
