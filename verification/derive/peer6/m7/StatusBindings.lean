import StatusExactCore
open GeneratedStatus StatusExact

namespace StatusBindings
structure Identity where
  gem : String
  path : String
  parameters : List (List String)
  deriving Lean.FromJson, DecidableEq
structure Binding where
  host : String
  name : String
  answer : String
  expected : Identity
  seen : Identity
  state : String
  kind : String
  ahead : Nat
  deps : List String
  deriving Lean.FromJson
structure Body where
  key : String
  active : String
  recorded : String
  computed : String
  allowed : List String
  deriving Lean.FromJson
structure Candidate where
  key : String
  name : String
  hosts : List String
  deriving Lean.FromJson
structure Table where
  bindings : List Binding
  bodies : List Body
  candidates : List Candidate
  deriving Lean.FromJson

def matchesDef (r : Binding) :=
  r.state == "defined" && r.kind == "def" && r.ahead == 0 &&
  decide (r.expected = r.seen) && r.deps.contains (r.answer ++ "#" ++ r.name ++ "@0")

def aligned (a : Body) :=
  a.active == "active" && !a.recorded.isEmpty && a.computed == a.recorded

def listed (a : Body) := aligned a && a.allowed.contains a.computed

def supports (t : Table) (policy : Body → Bool) (r : Binding) :=
  matchesDef r && r.deps.all fun k => t.bodies.any fun a => a.key == k && policy a

def calls (name : String) : List String :=
  match name with
  | "update" => ["update","assign_attributes","save"]
  | "update!" => ["update!","assign_attributes","save!"]
  | "toggle!" => ["toggle!","toggle","save"]
  | s => [s]

def ready (t : Table) (policy : Body → Bool) (q : Candidate) :=
  !q.hosts.isEmpty && q.hosts.all fun h =>
    (calls q.name).all fun n => t.bindings.any fun r =>
      r.host == h && r.name == n && supports t policy r

theorem dependencies (ok : ready t policy q = true) (host : h ∈ q.hosts)
    (call : n ∈ calls q.name) :
    ∃ r ∈ t.bindings, r.host = h ∧ r.name = n ∧ matchesDef r = true ∧
      ∀ k ∈ r.deps, ∃ a ∈ t.bodies, a.key = k ∧ policy a = true := by
  simp only [ready,Bool.and_eq_true,List.all_eq_true] at ok
  simpa [supports,and_assoc] using ok.2 h host n call

theorem admitted (ok : listed a = true) :
    a.active = "active" ∧ a.recorded = a.computed ∧ a.recorded ∈ a.allowed := by
  simp [listed,aligned] at ok
  exact ⟨ok.1.1.1,ok.1.2.symm,ok.1.2 ▸ ok.2⟩

def count (t : Table) (p : Body → Bool) := (t.candidates.filter (ready t p)).length
#print axioms dependencies
def indexed (t : Table) (b : Bundle) (q : Candidate) (i : Nat) :=
  b.keys[i]? == some q.key && ready t listed q && b.rows[i]?.any check

-- Contracts supply identity premises only. Results come from the
-- rollback-aware rule, including nil, never the historical return.
theorem normal (h : indexed t b q i = true) (selected : b.rows[i]? = some c)
    (arm : ty ∈ c.returns) (run : Run c.rule x) :
    b.keys[i]? = some q.key ∧ ready t listed q = true ∧ denotes ty x := by
  simp only [indexed,selected,Bool.and_eq_true,Option.any_some,beq_iff_eq] at h
  exact ⟨h.1.1,h.1.2,(checked h.2 arm run).2⟩

def storage (q : Candidate) := q.key.startsWith "::ActiveStorage::"
#print axioms normal
#print axioms admitted
end StatusBindings
open StatusBindings

def main (args : List String) : IO Unit := do
  let t ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Table))
  unless t.bindings.length == 140 && (t.bindings.map fun r => (r.host,r.name)).eraseDups.length == 140 &&
    t.bodies.length == 17 && (t.bodies.map Body.key).eraseDups.length == 17 &&
    t.candidates.length == 106 && (t.candidates.map Candidate.key).eraseDups.length == 106 &&
    t.bindings.all matchesDef && t.bodies.all aligned do throw (IO.userError "manifest")
  for a in t.bodies do
    let cut := {t with bodies := t.bodies.filter fun b => b.key != a.key}
    unless count cut aligned < count t aligned do throw (IO.userError "lost dependency")
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := Bundle))
  let hostSet := t.candidates.filter storage
  let strict := t.candidates.filter (ready t listed)
  unless count t aligned == 106 && strict.length == 84 &&
      hostSet.length == 15 && (strict.filter storage).length == 12 &&
      t.candidates.all (fun q => ready t listed q == (q.name != "toggle!")) &&
      strict.all (fun q => indexed t b q (b.keys.idxOf q.key)) do
    throw (IO.userError "different body or key")
  for r in t.bindings do
    let changed := t.bindings.map fun s =>
      if s.host == r.host && s.name == r.name then {s with ahead := 1} else s
    let damaged := {t with bindings := changed}
    unless count damaged aligned < 106 do throw (IO.userError "stale after override")
  IO.println (count t aligned,strict.length,hostSet.length,(strict.filter storage).length)
