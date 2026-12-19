import BreakJoin
open Body BreakWrite BreakUse EachFirst
namespace BreakPaths

inductive Code where
  | readBack
  | abort
  | step (op : Op) (rest : Code)
  | branch (yes no : Code)
  deriving Lean.FromJson

def paths : Code → List (List Op)
  | .readBack => [[]]
  | .abort => []
  | .step op c => (paths c).map (op :: ·)
  | .branch l r => paths l ++ paths r

inductive Reaches : Code → Map → Map → Prop
  | read : Reaches .readBack m m
  | step : Effect op m mid → Reaches c mid n → Reaches (.step op c) m n
  | left : Reaches l m n → Reaches (.branch l r) m n
  | right : Reaches r m n → Reaches (.branch l r) m n

theorem cover (h : Reaches c m n) :
    ∃ ops ∈ paths c, Effects ops m n := by
  induction h with
  | read => exact ⟨[],.head _,.done⟩
  | step e _ ih =>
    obtain ⟨ops,mem,run⟩ := ih
    exact ⟨_,List.mem_map.mpr ⟨ops,mem,rfl⟩,.step e run⟩
  | left _ ih =>
    obtain ⟨ops,mem,run⟩ := ih
    exact ⟨ops,List.mem_append_left _ mem,run⟩
  | right _ ih =>
    obtain ⟨ops,mem,run⟩ := ih
    exact ⟨ops,List.mem_append_right _ mem,run⟩

theorem realize (mem : ops ∈ paths c) (run : Effects ops m n) : Reaches c m n := by
  induction c generalizing ops m with
  | readBack =>
    simp [paths] at mem
    subst ops
    cases run
    exact .read
  | abort => cases mem
  | step op c ih =>
    obtain ⟨xs,h,rfl⟩ := List.mem_map.mp mem
    cases run with
    | step e r => exact .step e (ih h r)
  | branch l r a b =>
    rcases List.mem_append.mp mem with h|h
    · exact .left (a h run)
    · exact .right (b h run)

def infer (a : Atom) (c : Code) :=
  if (paths c).isEmpty then none else BreakJoin.collect a (paths c)

theorem sound {w : World} (permit : w.permits "array" (.array (x::xs)) = true)
    (first : (stop w a (x::xs)).run s = (.ok v,u))
    (run : Reaches c (write u.heap "@saved" v) n)
    (ok : infer a c = some ts) :
    ∃ b ∈ ts, Matches (label b) (Body.read n "@saved") := by
  obtain ⟨ops,mem,writes⟩ := cover run
  unfold infer at ok
  split at ok
  · contradiction
  · exact BreakJoin.sound permit first mem writes ok

#print axioms sound
#print axioms realize
end BreakPaths

namespace BreakPaths
deriving instance DecidableEq for Atom
deriving instance DecidableEq for Op

def check (a : Atom) (c : Code) (claims : List (List Op)) :=
  if claims = paths c then infer a c else none

theorem accepted (ok : check a c claims = some ts) :
    claims = paths c ∧ infer a c = some ts := by
  unfold check at ok
  split at ok
  · exact ⟨by assumption,ok⟩
  · contradiction

theorem missing (ok : check a c claims = some ts)
    (h : Reaches c m n) : ∃ ops ∈ claims, Effects ops m n := by
  rw [(accepted ok).1]
  exact cover h

#print axioms missing
end BreakPaths

structure Evidence where
  code : BreakPaths.Code
  claims : List (List Op)
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List Evidence))
  IO.println (Lean.toJson (rows.map fun e =>
    (BreakPaths.check .text e.code e.claims).map fun ts => (ts.map label).eraseDups)).compress
