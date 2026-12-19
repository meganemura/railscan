import StatusClosureCore
open GeneratedStatus StatusExact StatusClosure

namespace StatusHosts
structure Evidence where
  host : String
  path : List String
  conflicts : List String
  provider : String
  returns : List String
  deriving Lean.FromJson
structure Entry where
  key : String
  calls : List String
  evidence : List Evidence
  deriving Lean.FromJson

def matchesHost (c : Cert) (e : Evidence) :=
  e.path.contains e.host && e.conflicts.isEmpty && !e.provider.isEmpty && e.returns == c.returns

def gate (r : Entry) (c : Cert) :=
  !r.calls.isEmpty && !r.evidence.isEmpty && r.evidence.all (matchesHost c)

def restrict (r : Entry) (c : Cert) :=
  if gate r c then c else {c with active := []}

theorem guarded (ok : check (restrict r c) = true) :
    check c = true ∧ gate r c = true := by
  unfold restrict at ok
  split at ok
  · exact ⟨ok,by assumption⟩
  · cases hd : c.deps with
    | nil => simp [check,hd] at ok
    | cons a as => simp [check,hd] at ok

theorem eachHost (ok : check (restrict r c) = true) (mem : e ∈ r.evidence) :
    e.host ∈ e.path ∧ e.conflicts = [] ∧ e.returns = c.returns := by
  have h := (guarded ok).2
  simp only [gate,Bool.and_eq_true] at h
  have p := List.all_eq_true.mp h.2 e mem
  simp [matchesHost] at p
  exact ⟨p.1.1.1,p.1.1.2,p.2⟩
#print axioms eachHost
end StatusHosts
open StatusHosts

def main (args : List String) : IO Unit := do
  let read := fun i => IO.FS.readFile (args.drop i).head!
  let b ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := Bundle))
  let g ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := List Node))
  let ds ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := List Entry))
  unless ds.map Entry.key == b.keys && b.rows.length == ds.length do throw (IO.userError "key")
  let rows := ds.zipWith restrict b.rows
  let kept := rows.filter check
  unless kept.length == 127 && closed {b with rows} g (g.map Node.key) &&
      (ds.zip b.rows).all (fun (d,c) => d.evidence.all fun e =>
        !gate {d with evidence := {e with conflicts := ["override"]} :: d.evidence} c) do
    throw (IO.userError "host audit")
  IO.println (kept.length,(kept.map fun c => c.returns.length).sum,g.length)
