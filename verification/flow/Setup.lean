import Yield
namespace Yield.Setup
open Observer

-- Two initialized locals, then arbitrary allocation, copy and append.
-- Slot zero and one are distinct. Fresh ids start at two.
structure Store where
  env : Bool → Nat
  heap : Heap
  fresh : Nat

def init (a b : List Tag) : Store :=
  ⟨fun x => if x then 1 else 0, fun i => if i = 0 then a else b, 2⟩

inductive Cmd where
  | alloc (dst : Bool) (items : List Tag)
  | copy (dst src : Bool)
  | push (dst : Bool) (value : Tag)

def bind (env : Bool → Nat) (dst : Bool) (id : Nat) : Bool → Nat :=
  fun x => if x = dst then id else env x

def applyCmd (s : Store) : Cmd → Store
  | .alloc dst items =>
    ⟨bind s.env dst s.fresh, fun i => if i = s.fresh then items else s.heap i, s.fresh + 1⟩
  | .copy dst src => { s with env := bind s.env dst (s.env src) }
  | .push dst value => { s with heap := step s.heap ⟨s.env dst,value,none⟩ }

def valid (s : Store) := ∀ x, s.env x < s.fresh

theorem preserves (s : Store) (h : valid s) (cmd : Cmd) : valid (applyCmd s cmd) := by
  intro x
  cases cmd with
  | alloc dst items =>
    change bind s.env dst s.fresh x < s.fresh + 1
    unfold bind
    split
    · exact Nat.lt_succ_self _
    · exact Nat.lt_succ_of_lt (h x)
  | copy dst src =>
    change bind s.env dst (s.env src) x < s.fresh
    unfold bind
    split
    · exact h src
    · exact h x
  | push => exact h x

theorem unrelated {s : Store} (h : valid s) {x dst : Bool} (diff : x ≠ dst)
    (items : List Tag) :
    let t := applyCmd s (.alloc dst items)
    t.heap (t.env x) = s.heap (s.env x) := by
  simp [applyCmd, bind, diff, Nat.ne_of_lt (h x)]

def setup (a b : List Tag) (cmds : List Cmd) := cmds.foldl applyCmd (init a b)

theorem fresh (a b : List Tag) (cmds : List Cmd) : valid (setup a b cmds) := by
  have go (s : Store) (h : valid s) (cs : List Cmd) : valid (cs.foldl applyCmd s) := by
    induction cs generalizing s with
    | nil => exact h
    | cons c cs ih => exact ih _ (preserves s h c)
  apply go
  intro x
  cases x <;> simp [init]

-- Resolve writes and length tests independently. Aliases in the loop
-- body are stable by grammar, so the same preparation covers every step.
structure Action where
  dst : Bool
  value : Tag
  guard : Option (Bool × Nat)

def resolve (s : Store) (a : Action) : Push :=
  ⟨s.env a.dst, a.value, a.guard.map (fun (x,n) => (s.env x,n))⟩

def approve (s : Store) (fromVar : Bool) (body : List Action) :=
  (s.heap (s.env fromVar)).all (fun v => decide (v = Tag.token)) &&
    check (s.env fromVar) (body.map (resolve s)) (fun i => (s.heap i).length)

theorem allIterations {s fromVar body v} (ok : approve s fromVar body = true)
    (seen : Seen (s.env fromVar) (body.map (resolve s)) s.heap 0 v) : v = .token := by
  obtain ⟨clean,checked⟩ := Bool.and_eq_true_iff.mp ok
  exact everyYield checked (fun _ => Nat.le_refl _)
    (fun _ h => of_decide_eq_true (List.all_eq_true.mp clean _ h)) seen

example : approve (setup [.token,.external] [] []) false [] = false := by decide +kernel
example : approve (setup [.token] [] [.copy true false, .alloc false [.token], .push true .external])
    false [] = true := by decide +kernel
example : approve (setup [.token] [] [.copy true false, .alloc false [.token], .push true .external])
    true [] = false := by decide +kernel

#print axioms fresh
#print axioms unrelated
#print axioms allIterations
end Yield.Setup
