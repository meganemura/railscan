import Lean.Data.Json
namespace RecordOrigins

structure Source where
  id : Nat
  owner : String
  side : String
  name : String
  provider : String
  file : String
  types : List String
  access : String
  deriving Lean.FromJson

structure Entry where
  origin : String
  access : String
  deriving Lean.FromJson

structure Host where
  host : String
  chain : List Entry
  source : Option Nat
  actual : Option String
  actualTypes : Option (List String)
  deriving Lean.FromJson

structure Row where
  iface : String
  name : String
  hosts : List Host
  before : List String
  after : List String
  status : String
  file : String
  deriving Lean.FromJson

structure Inventory where
  sources : Array Source
  all : List Row
  deriving Lean.FromJson

def selected (h : Host) :=
  (h.chain.find? fun e => !e.access.isEmpty).bind fun e =>
    if e.access == "public" then some e.origin else none

def resolve (xs : Array Source) (h : Host) := h.source.bind fun i => xs[i]?

def linked (r : Row) (h : Host) (s : Source) :=
  h.source == some s.id && selected h == some s.owner && s.name == r.name &&
  s.side == "false" && s.access == "public" && s.types == r.after &&
  h.actualTypes == some r.after &&
  (if r.iface.endsWith "::_Shared" then h.actual == some s.provider
   else h.actual == some r.iface) &&
  (if r.status == "primary" then s.provider == r.iface else s.provider != r.iface)

def backed (xs : Array Source) (r : Row) :=
  !r.hosts.isEmpty && !r.after.isEmpty &&
    r.hosts.all fun h => (resolve xs h).any (linked r h)

def check (xs : Array Source) (r : Row) :=
  match r.status with
  | "derive" => r.before != r.after && backed xs r
  | "primary" | "copy" => r.before == r.after && backed xs r
  | "missing" | "other" => r.before == r.after
  | _ => false

theorem origin (ok : backed xs r = true) (mem : h ∈ r.hosts) :
    ∃ s, resolve xs h = some s ∧ selected h = some s.owner ∧
      s.name = r.name ∧ s.side = "false" ∧ s.access = "public" ∧
      s.types = r.after ∧ h.actualTypes = some r.after := by
  simp only [backed,Bool.and_eq_true] at ok
  have v := List.all_eq_true.mp ok.2 h mem
  cases eq : resolve xs h with
  | none => simp [eq] at v
  | some s =>
    simp only [eq,Option.any_some,linked,Bool.and_eq_true,beq_iff_eq] at v
    obtain ⟨⟨⟨⟨⟨⟨⟨⟨_,a⟩,n⟩,side⟩,vis⟩,ty⟩,act⟩,_⟩,_⟩ := v
    exact ⟨s,rfl,a,n,side,vis,ty,act⟩

-- Contract semantics includes receiver, inputs, states and normal
-- result. In particular self has the same interpretation on both sides.
theorem transfer (ok : backed xs r = true) (mem : h ∈ r.hosts)
    (valid : String → String → String → List String → Prop)
    (sound : ∀ s, resolve xs h = some s → valid h.host s.owner s.name s.types) :
    ∃ owner, selected h = some owner ∧ valid h.host owner r.name r.after := by
  obtain ⟨s,eq,sel,name,_,_,ty,_⟩ := origin ok mem
  exact ⟨s.owner,sel,by rw [← name,← ty]; exact sound s eq⟩

def keep (live : Nat → Bool) (r : Row) :=
  r.hosts.all fun h => h.source.any live

theorem lost (mem : h ∈ r.hosts) (id : h.source = some i) (cut : live i = false) :
    keep live r = false := by
  apply Bool.eq_false_iff.mpr
  intro yes
  have v := List.all_eq_true.mp yes h mem
  simp [id,cut] at v

#print axioms transfer
#print axioms lost
end RecordOrigins
open RecordOrigins

structure Demand where
  iface : String
  name : String
  file : String
  hosts : List String
  deriving Lean.FromJson, BEq

def demand (r : Row) : Demand :=
  ⟨r.iface,r.name,r.file,r.hosts.map Host.host⟩

def main (args : List String) : IO Unit := do
  let d ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Inventory))
  let dom ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Demand))
  let rows := d.all.filter (fun r => ["primary","copy","derive"].contains r.status)
  unless d.sources.size == 613 && d.all.length == 552 && rows.length == 41 &&
      dom == d.all.map demand && d.all.all (check d.sources) &&
      d.sources.toList.map Source.id == List.range 613 &&
      (d.sources.toList.map fun s => (s.owner,s.side,s.name)).eraseDups.length == 613 do
    throw (IO.userError "bad interface evidence")
  let mut swaps := 0
  let mut multi := 0
  for r in rows do
    if r.hosts.length > 1 then
      multi := multi + 1
      if demand r == demand {r with hosts := r.hosts.tail} then throw (IO.userError "omission")
    for h in r.hosts do
      let some s := resolve d.sources h | throw (IO.userError "source")
      for t in d.sources do
        if s.id != t.id && s.name == t.name && s.types == t.types then
          let hosts := r.hosts.map fun k => if k.host == h.host then {k with source := some t.id} else k
          if backed d.sources {r with hosts} then throw (IO.userError "substitution")
          swaps := swaps + 1
  let cuts := d.sources.toList.map fun s => (rows.filter fun r => !keep (· != s.id) r).length
  IO.println (rows.length,rows.flatMap Row.hosts |>.length,swaps,multi,cuts.sum,(cuts.filter (· > 0)).length)
