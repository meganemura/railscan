import StatusCallerCore
open GeneratedStatus StatusCaller

namespace StatusExact

-- The free model allows interruption before assignment at every
-- transaction layer. No reachability claim for a particular callback.
theorem complete (r : Rule) (x : Option Bool) (ok : admits (bound r) x) :
    Run r x := by
  induction r with
  | bang =>
    cases x with
    | none => cases ok
    | some b => cases b with
      | false => cases ok
      | true => exact .bang
  | save =>
    cases x with
    | none => cases ok
    | some => exact .save
  | predicate =>
    cases x with
    | none => cases ok
    | some => exact .compare
  | forward _ ih => exact .send (ih ok)
  | wrap r ih =>
    cases x with
    | none => exact .interrupted
    | some b =>
      apply Run.assigned
      apply ih
      cases b <;> exact ok

theorem reflect (b : Bound) (x : Option Bool) (h : denotes (rbs b) x) : admits b x := by
  rcases b with ⟨a,c⟩
  cases a <;> cases c <;> rcases x with _ | (_|_) <;> simp_all [rbs,admits,denotes]

theorem exactArm {c : Cert} (ok : check c = true) (mem : t ∈ c.returns) :
    Run c.rule x ↔ denotes t x := by
  constructor
  · exact fun run => (checked ok mem run).2
  · intro h
    simp only [check,Bool.and_eq_true] at ok
    rw [beq_iff_eq.mp (List.all_eq_true.mp ok.2 t mem)] at h
    exact complete _ _ (reflect _ _ h)

theorem caller (p : Pair) (ok : verify p = true) :
    Exit p.source.rule p.ctx x ↔ denotes p.result x := by
  constructor
  · exact fun path => (composed ok path).2
  · intro h
    simp only [verify,Bool.and_eq_true,beq_iff_eq] at ok
    rw [ok.2] at h
    have run := complete _ _ (reflect _ _ h)
    cases e : p.ctx <;> rw [e] at run <;> simp only [lift] at run
    · cases run with | send r => exact .tail r
    · cases run with
      | assigned r => exact .tail r
      | interrupted => exact .skip
    · cases run with
      | assigned r => exact .tail r
      | interrupted => exact .rollback
#print axioms exactArm
#print axioms caller
end StatusExact

namespace StatusExact
structure Use where
  index : Nat
  target : String
  ctx : Context
  result : String
  deriving Lean.FromJson

structure Bundle where
  keys : List String
  rows : List Cert
  uses : List Use
  deriving Lean.FromJson

def linked (b : Bundle) (u : Use) : Bool :=
  b.keys[u.index]? == some u.target &&
  (b.rows[u.index]?).any fun c => verify ⟨c,u.ctx,u.result⟩

theorem atSite (ok : linked b u = true) :
    b.keys[u.index]? = some u.target ∧
    ∃ c, b.rows[u.index]? = some c ∧ ∀ x, Exit c.rule u.ctx x ↔ denotes u.result x := by
  simp only [linked,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.1,?_⟩
  cases h : b.rows[u.index]? with
  | none => simp [h] at ok
  | some c =>
    have v : verify ⟨c,u.ctx,u.result⟩ = true := by simpa [h] using ok.2
    exact ⟨c,rfl,fun _ => caller _ v⟩

def controls (b : Bundle) (u : Use) : Bool :=
  linked b u && !(linked b {u with index := b.keys.length}) &&
  !(linked b {u with result := "true"}) &&
  b.rows.zipIdx.any fun (c,i) =>
    i != u.index && verify ⟨c,u.ctx,u.result⟩ && !linked b {u with index := i}

#print axioms atSite
end StatusExact
open StatusExact

def main (args : List String) : IO Unit := do
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Bundle))
  unless b.keys.length == 142 && b.keys.eraseDups.length == 142 && b.rows.length == 142 &&
    b.rows.all (fun c => check c && !check {c with active := []}) &&
    b.uses.length == 10 && b.uses.all (controls b) do throw (IO.userError "status mismatch")
  IO.println (b.rows.length, (b.rows.map fun c => c.returns.length).sum, b.uses.length)
