import Lean.Data.Json

namespace Composition

inductive Tag where
  | money | zero | absent | integer | string | strings | raised
  deriving DecidableEq, Lean.ToJson

-- Contracts of normal steps in the small language. Raised is the
-- tracked nil receiver exception, not a complete exception inventory.
inductive Step : String → Tag → Tag → Prop where
  | project (v) : Step "project" v v
  | cents : Step "cents" .money .integer
  | miss : Step "cents" .absent .raised
  | format : Step "format" .integer .string
  | append : Step "append" .string .strings
  | construct : Step "new" .integer .money
  | safeRead : Step "safeCents" .money .integer
  | skip : Step "safeCents" .absent .absent
  | propagate (s) : Step s .raised .raised

def transfer : String → Tag → Option Tag
  | _, .raised => some .raised
  | "new", .integer => some .money
  | "safeCents", .money => some .integer
  | "safeCents", .absent => some .absent
  | "project", t => some t
  | "cents", .money => some .integer
  | "cents", .absent => some .raised
  | "format", .integer => some .string
  | "append", .string => some .strings
  | _, _ => none

inductive Run : Tag → List String → Tag → Prop where
  | stop (t) : Run t [] t
  | next {t s u ss v} : Step s t u → Run u ss v → Run t (s :: ss) v

def execute (t : Tag) : List String → Option Tag
  | [] => some t
  | s :: ss => (transfer s t).bind fun u => execute u ss

theorem sim {t ss v} (h : Run t ss v) : execute t ss = some v := by
  induction h with
  | stop => rfl
  | next step _ ih =>
    have he : ∀ {s i o}, Step s i o → transfer s i = some o := by
      intro s i o hs
      cases hs with
      | project => cases i <;> rfl
      | _ => rfl
    rw [execute, he step]
    exact ih

-- Each row represents one possible input at one reachable definition.
-- Unknown is distinct from a known nil, and poisons the whole join.
structure Path where
  known : Bool
  nilOnly : Bool
  seed : Option String := none
  ops : List String
  deriving Lean.FromJson, DecidableEq

def inputs (p : Path) : List Tag :=
  match p.seed with
  | some "noneSum" => [.zero]
  | some "sqlRows" | some "emptySum" => [.integer]
  | some "noneMax" | some "emptyMax" => [.absent]
  | some "money" => [.money]
  | some "integer" => [.integer]
  | some "nil" => [.absent]
  | some _ => []
  | none => if p.nilOnly then [.absent] else [.money,.absent]

def join (ps : List Path) : Option (List Tag) :=
  if !ps.isEmpty && ps.all (fun p => p.known && (!(inputs p).isEmpty &&
      (inputs p).all fun t => (execute t p.ops).isSome)) then
    some ((ps.flatMap fun p => (inputs p).filterMap fun t => execute t p.ops).eraseDups)
  else none

theorem covered {ps ts p t v} (checked : join ps = some ts)
    (path : p ∈ ps) (input : t ∈ inputs p) (run : Run t p.ops v) :
    p.known = true ∧ v ∈ ts := by
  unfold join at checked
  split at checked
  · rename_i h
    cases checked
    have hp := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).2 p path
    exact ⟨(Bool.and_eq_true_iff.mp hp).1,List.mem_eraseDups.mpr
      (List.mem_flatMap.mpr ⟨p,path,List.mem_filterMap.mpr ⟨t,input,sim run⟩⟩)⟩
  · contradiction

def render (ts : List Tag) : Option String :=
  match ts.filter (· != .raised) with
  | [.money,.absent] | [.absent,.money] => some "::Money?"
  | [.integer,.absent] | [.absent,.integer] => some "::Integer?"
  | [.money,.zero] => some "::Money | 0"
  | [.string] => some "::String"
  | [.strings] => some "::Array[::String]"
  | _ => none

def accepts (r : String) (v : Tag) : Prop :=
  (r = "::Money?" ∧ (v = .money ∨ v = .absent)) ∨
  (r = "::Integer?" ∧ (v = .integer ∨ v = .absent)) ∨
  (r = "::Money | 0" ∧ (v = .money ∨ v = .zero)) ∨
  (r = "::String" ∧ v = .string) ∨ (r = "::Array[::String]" ∧ v = .strings)

theorem normal {ps ts p t v r} (checked : join ps = some ts)
    (path : p ∈ ps) (input : t ∈ inputs p) (run : Run t p.ops v)
    (ok : render ts = some r) (ret : v ≠ .raised) : accepts r v := by
  have h : v ∈ ts.filter (· != .raised) :=
    List.mem_filter.mpr ⟨(covered checked path input run).2, by simp [ret]⟩
  unfold render at ok
  split at ok <;> simp_all [accepts]
  · exact Or.inl h.symm
  · exact Or.inr (Or.inl h.symm)

#print axioms normal
-- One named position in a separately extracted, ordered population.
-- A missing proof plan is visible as an imported premise.
structure Slot where
  id : String
  prior : String
  paths : Option (List Path)
  rule : String
  enabled : Bool
  deriving Lean.FromJson

-- Reconstruct the branch population from the independently supplied rule.
-- A nil arm matters even when it only raises and cannot affect normal RBS.
def branches (active : Bool) (rule : String) : List Path :=
  let arm := fun input ops => Path.mk active false (some input) ops
  let cast := [arm "money" [],arm "integer" ["new"],arm "nil" []]
  let decode := [arm "integer" ["new"],arm "nil" []]
  let extend := fun (ps : List Path) (tail : List String) =>
    ps.map fun p => {p with ops := p.ops ++ tail}
  match rule with
  | "cast" => cast
  | "deserialize" => decode
  | "serialize" => extend cast ["safeCents"]
  -- SQL values, SQL empty and the Rails none shortcut, in order.
  | "sqlSum" => [arm "sqlRows" ["new"],arm "emptySum" ["new"],arm "noneSum" []]
  | "sqlMax" => [arm "sqlRows" ["new"],arm "emptyMax" [],arm "noneMax" []]
  | "reader" => cast ++ decode
  | "delegate" => extend (cast ++ decode) ["project"]
  | "summary" => extend (cast ++ decode) ["cents","format"]
  | "lines" => extend (cast ++ decode) ["cents","format","append"]
  | _ => []

def aligned (s : Slot) : Bool :=
  if s.rule == "import" then s.paths.isNone
  else !(branches s.enabled s.rule).isEmpty &&
    decide (s.paths = some (branches s.enabled s.rule))

def expected (slot : Slot) : String :=
  match slot.paths with
  | none => slot.prior
  | some ps => ((join ps).bind render).getD "untyped"

def emit (s : Slot) := (s.id,expected s)

structure Batch where
  slots : List Slot
  observed : List (String × String)
  deriving Lean.FromJson

def check (b : Batch) : Bool :=
  (b.slots.all aligned && decide (b.slots.map Slot.id).Nodup) && decide (b.observed = b.slots.map emit)

theorem noOmission {b : Batch} (ok : check b = true) {s} (hs : s ∈ b.slots)
    (derived : s.rule ≠ "import") :
    s.paths = some (branches s.enabled s.rule) := by
  have all := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).1
  have a := List.all_eq_true.mp all s hs
  simp [aligned,derived] at a
  exact a.2

#print axioms noOmission

theorem replay {b : Batch} (ok : check b = true) {k r}
    (atSite : (k,r) ∈ b.observed) :
    ∃ s ∈ b.slots, s.id = k ∧ expected s = r := by
  have eq := of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2
  rw [eq] at atSite
  simpa [emit] using atSite

theorem complete {b : Batch} (ok : check b = true) {s} (hs : s ∈ b.slots) :
    (s.id,expected s) ∈ b.observed := by
  rw [of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2]
  exact List.mem_map.mpr ⟨s,hs,rfl⟩

#print axioms replay
#print axioms complete
#print axioms covered
end Composition

open Lean Composition
def main (args : List String) : IO Unit := do
  if let ["check",source] := args then
    let batches ← IO.ofExcept (fromJson? (α := List Batch) (← IO.ofExcept (Json.parse (← IO.FS.readFile source))))
    IO.println (toJson (batches.map Composition.check)).compress
    return
  let [file] := args | throw (IO.userError "expected paths")
  let rows ← IO.ofExcept (fromJson? (α := List (List Path)) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (rows.map fun ps => (Composition.join ps).map fun ts =>
    (render ts, ts.contains Tag.raised))).compress
