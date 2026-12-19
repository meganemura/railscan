import InnerCore
open InnerSend

abbrev Keep := String → String → Bool

def keepRef (keep : Keep) (r : Ref) := r.hosts.all fun h => keep h r.name

def reduced (cs : List Cert) (keep : Keep) :=
  cs.filter fun c => keep c.host c.name

-- A whole declaration survives exactly when every host still has
-- evidence. In particular unrelated invalidations do not cost rows.
theorem exactCut {cs : List Cert} {r : Ref} (ok : accepts cs r = true) (keep : Keep) :
    accepts (reduced cs keep) r = true ↔ keepRef keep r = true := by
  constructor
  · intro h
    apply List.all_eq_true.mpr
    intro host mem
    obtain ⟨c,hc,ch,cn,_⟩ := evidence h mem
    simpa [ch,cn] using (List.mem_filter.mp hc).2
  · intro h
    simp only [accepts, Bool.and_eq_true] at ok ⊢
    have base : accepts cs r = true := by simpa only [accepts, Bool.and_eq_true] using ok
    refine ⟨ok.1, List.all_eq_true.mpr ?_⟩
    intro host mem
    obtain ⟨c,hc,ch,cn,good,result⟩ := evidence base mem
    apply List.any_eq_true.mpr
    refine ⟨c,List.mem_filter.mpr ⟨hc,?_⟩,?_⟩
    · rw [ch,cn]
      exact List.all_eq_true.mp h host mem
    · simp [ch,cn,good,result]

#print axioms exactCut

structure Trial where
  dropNames : List String
  dropHosts : List String
  active : List Bool
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let read := fun i => IO.FS.readFile (args.drop i).head!
  let cs ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := List Cert))
  let rs ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := List Ref))
  let ts ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := List Trial))
  unless rs.length == 687 && rs.all (accepts cs) && ts.length == 47 do
    throw (IO.userError "incomplete input")
  for t in ts do
    let keep : Keep := fun host name => !(t.dropHosts.contains host || t.dropNames.contains name)
    unless rs.map (keepRef keep) == t.active do throw (IO.userError "stale projection")
  IO.println ts.length
