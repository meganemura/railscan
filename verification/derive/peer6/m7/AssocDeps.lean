import Lean
namespace AssocDeps
structure Rule where
  head : Nat
  need : List String
  refs : List Nat
  deriving Lean.FromJson

def active (live : String → Bool) (r : Rule) := r.need.all live
def ready (live : String → Bool) (known : List Nat) (r : Rule) :=
  active live r && r.refs.all known.contains

inductive Derives (rules : List Rule) (live : String → Bool) : Nat → Prop
  | step (r : Rule) (mem : r ∈ rules) (enabled : active live r = true)
      (links : ∀ i ∈ r.refs, Derives rules live i) : Derives rules live r.head

def add (live : String → Bool) (known : List Nat) (r : Rule) :=
  if ready live known r && !known.contains r.head then r.head :: known else known

def closed (rs : List Rule) (live : String → Bool) (ks : List Nat) :=
  rs.all fun r => !ready live ks r || ks.contains r.head

theorem supported {rs : List Rule} {ks : List Nat} (sub : ∀ r ∈ rs, r ∈ rules)
    (init : ∀ i ∈ ks, Derives rules live i) :
    ∀ i ∈ rs.foldl (add live) ks, Derives rules live i := by
  induction rs generalizing ks with
  | nil => exact init
  | cons r tail ih =>
    apply ih (fun q m => sub q (by simp [m]))
    intro i hi
    unfold add at hi
    split at hi
    · rename_i ok
      simp [ready] at ok
      rcases List.mem_cons.mp hi with eq | old
      · subst i
        exact .step r (sub r (by simp)) ok.1.1 (fun x h => init x (ok.1.2 x h))
      · exact init _ old
    · exact init _ hi

theorem maximal (ok : closed rules live ks = true) (d : Derives rules live i) : i ∈ ks := by
  induction d with
  | step r mem enabled _ ih =>
    have check := List.all_eq_true.mp ok r mem
    have hit : ready live ks r = true := by simp [ready,enabled]; exact ih
    simpa [hit] using check

def replay (rules : List Rule) (live : String → Bool) : Option (List Nat) :=
  let ks := rules.foldl (add live) []
  if closed rules live ks then some ks else none

theorem exactResult (ok : replay rules live = some ks) :
    i ∈ ks ↔ Derives rules live i := by
  unfold replay at ok
  simp at ok
  obtain ⟨cl,rfl⟩ := ok
  exact ⟨supported (fun _ m => m) (by simp) _,maximal cl⟩

theorem application {P : Nat → Prop} (ok : replay rules live = some ks)
    (usable : ∀ r ∈ rules, active live r = true → (∀ j ∈ r.refs, P j) → P r.head)
    (mem : i ∈ ks) : P i := by
  have d := (exactResult ok).mp mem
  clear mem
  induction d with
  | step r h a _ ih => exact usable r h a ih
#print axioms exactResult
#print axioms application
theorem transport (sub : ∀ r ∈ rs, r ∈ rules)
    (d : Derives rs live i) : Derives rules live i := by
  induction d with
  | step r m a _ ih => exact .step r (sub r m) a ih

theorem scheduled (perm : List.Perm order rules)
    (ok : replay order live = some ks) : i ∈ ks ↔ Derives rules live i := by
  rw [exactResult ok]
  exact ⟨transport (fun _ => perm.mem_iff.mp),transport (fun _ => perm.mem_iff.mpr)⟩

#print axioms scheduled
def schedule (rules : List Rule) (ranks : List Nat) :=
  ((rules.zip ranks).mergeSort (fun a b => a.2 <= b.2)).map Prod.fst

theorem permutation {rules : List Rule} {ranks : List Nat} (same : rules.length = ranks.length) :
    List.Perm (schedule rules ranks) rules := by
  unfold schedule
  have eq := List.map_fst_zip (l₁ := rules) (l₂ := ranks) (Nat.le_of_eq same)
  exact (List.mergeSort_perm _ _).map Prod.fst |>.trans (by rw [eq])

theorem checkedSchedule {rules : List Rule} {ranks : List Nat} (same : rules.length = ranks.length)
    (ok : replay (schedule rules ranks) live = some ks) :
    i ∈ ks ↔ Derives rules live i :=
  scheduled (permutation same) ok

#print axioms checkedSchedule
end AssocDeps

open AssocDeps
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let rules ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_rules.json")) >>= Lean.fromJson? (α := List Rule))
  let cases ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_cuts.json")) >>= Lean.fromJson? (α := List (List String × List Nat)))
  let orders ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_order.json")) >>= Lean.fromJson? (α := List (List Nat)))
  unless orders.length == cases.length do throw (IO.userError "count")
  let mut out := #[]
  for ((cut,expected),indices) in cases.zip orders do
    unless indices.mergeSort == List.range rules.length do throw (IO.userError "permutation")
    let order := schedule rules indices
    let some ks := replay order (fun k => !cut.contains k) | throw (IO.userError "closure")
    let lost := (List.range 782).filter (fun i => !ks.contains i)
    unless lost == expected && ks.length + lost.length == 782 do throw (IO.userError "mismatch")
    out := out.push lost
  let seed := Rule.mk 0 [] []
  let back := Rule.mk 0 [] [1]
  let forward := Rule.mk 1 [] [0]
  let on := fun (_ : String) => true
  unless replay [back,forward] on == some [] && replay [forward,seed] on == none &&
      replay [seed,forward,back] on == some [1,0] do throw (IO.userError "cycles")
  IO.FS.writeFile (dir ++ "assoc_lost.json") (Lean.toJson out).compress
  IO.println s!"{cases.length} verified cuts and three cycle/order controls"
