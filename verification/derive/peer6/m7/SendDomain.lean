import InnerCore

structure Demand where
  view : String
  name : String
  hosts : List String
  deriving Lean.FromJson, DecidableEq

def key (r : Ref) : Demand := ⟨r.view,r.name,r.hosts⟩

def complete (ds : List Demand) (rs : List Ref) : Bool :=
  ds.all fun d => rs.any fun r => key r == d

theorem required {ds rs} (h : complete ds rs = true)
    {d : Demand} (mem : d ∈ ds) : ∃ r ∈ rs, key r = d := by
  simpa using List.all_eq_true.mp h d mem

theorem supported {ds rs cs} (h : complete ds rs = true)
    (ok : rs.all (accepts cs) = true) {d : Demand} (mem : d ∈ ds)
    {host} (used : host ∈ d.hosts) :
    ∃ r ∈ rs, key r = d ∧ ∃ c ∈ cs, c.host = host ∧ c.name = d.name ∧
      InnerSend.check c = true ∧ c.outer = r.result := by
  obtain ⟨r,hr,eq⟩ := required h mem
  subst d
  exact ⟨r,hr,rfl,evidence (List.all_eq_true.mp ok r hr) used⟩

def main (args : List String) : IO Unit := do
  let read := fun i => IO.FS.readFile (args.drop i).head!
  let ds ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := List Demand))
  let rs ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := List Ref))
  let cs ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := List InnerSend.Cert))
  unless ds.length == 687 && ds.eraseDups.length == 687 && rs.length == 687 &&
      complete ds rs && rs.all (accepts cs) do throw (IO.userError "domain mismatch")
  let changed := rs.map fun r =>
    if r.hosts.length > 1 then {r with hosts := r.hosts.tail ++ [r.hosts.getLast!] } else r
  let edges := fun (xs : List Ref) => (xs.map fun r => r.hosts.length).sum
  unless edges changed == edges rs && changed.all (accepts cs) &&
    !complete ds changed do throw (IO.userError "bad duplicate control")
  IO.println (rs.length,edges rs,(ds.filter fun d => !(changed.map key).contains d).length)
