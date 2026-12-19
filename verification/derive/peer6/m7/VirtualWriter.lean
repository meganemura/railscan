import ClosedInputCore
namespace VirtualWriter
open ClosedInput

inductive Kind where
  | derived | accessor
  deriving Lean.FromJson

structure Entry where
  key : String
  kind : Kind
  input : String
  output : String
  deriving Lean.FromJson

def valid (e : Entry) :=
  e.input == "::String" &&
    match e.kind with
    | .derived => e.key == "password" && e.output == "::String?"
    | .accessor => ["password_confirmation","password_challenge"].contains e.key &&
        e.output == "::String"

-- Caller supplies text. A derived writer delegates nonempty text to
-- an ordinary String-producing transform and a backing writer.
inductive Write (transform : String → String → Prop)
    (backing : String → Option String → Prop) :
    Kind → Option String → String → Option String → Option String → Prop where
  | accessor : Write transform backing .accessor prior s (some s) (some s)
  | empty : Write transform backing .derived prior "" prior none
  | value : s ≠ "" → transform s digest → backing digest v →
      Write transform backing .derived prior s (some s) v

def Fits (ty : String) (v : Option String) :=
  ty = "::String?" ∨ (ty = "::String" ∧ v.isSome)

theorem normal {e : Entry} (ok : valid e = true)
    (w : Write tr back e.kind old s next v) :
    Fits e.output v ∧ (next = old ∨ next = some s) := by
  cases e with
  | mk key kind input output =>
    cases kind <;> cases w <;> simp_all [valid,Fits]

structure Site where
  packet : Packet
  entries : List Entry
  enabled : Bool
  deriving Lean.FromJson

def extra (p : Site) (a : Argument) :=
  p.enabled && p.packet.evidence.owner == "::User" &&
  !p.packet.evidence.protectedKeys.contains a.key &&
  p.entries.any fun e => valid e && e.key == a.key && e.input == a.atom

def ordinary (p : Site) : Packet :=
  {p.packet with args := p.packet.args.filter (fun a => !extra p a)}

def accepts (p : Site) :=
  decide (p.packet.args.map Argument.key).Nodup && ClosedInput.accepts (ordinary p)

theorem partition {p : Site} (h : accepts p = true) (a : Argument)
    (m : a ∈ p.packet.args) :
    (∃ t, ⟨a.key,t⟩ ∈ p.packet.evidence.decoded ∧ has a.atom t) ∨
    (p.enabled = true ∧ p.packet.evidence.owner = "::User" ∧
      a.key ∉ p.packet.evidence.protectedKeys ∧
      ∃ e ∈ p.entries, valid e = true ∧ e.key = a.key ∧ e.input = a.atom) := by
  by_cases q : extra p a = true
  · right
    simpa [extra,List.any_eq_true,and_assoc] using q
  · left
    have old := (Bool.and_eq_true _ _).mp h
    exact within old.2 _ _ (List.mem_map.mpr ⟨a,List.mem_filter.mpr ⟨m,by simp [q]⟩,rfl⟩)

#print axioms normal
#print axioms partition
end VirtualWriter
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List VirtualWriter.Site)
    | throw (IO.userError "invalid sites")
  IO.println (toJson (rows.map VirtualWriter.accepts)).compress
