import HydratorCalls
namespace ThreadSize
open HydratorCalls

structure Cell where
  kind : Kind
  loaded : Bool

inductive Op where
  | index | length | reset | pass | replace (next : Cell)

def applyOp (c : Cell) : Op → Cell
  | .index | .length => {c with loaded := true}
  | .reset => {c with loaded := false}
  | .pass => c
  | .replace v => v

def size (c : Cell) : Value :=
  if c.loaded then .int else if c.kind == .grouped then .counts else .int

theorem refines (c : Cell) : Target c.kind .size (size c) := by
  unfold size
  split
  · exact .size
  · split
    · rename_i h
      rw [eq_of_beq h]
      exact .group
    · exact .size

def safe (c : Cell) := c.loaded = true ∨ c.kind ≠ .grouped

theorem criterion (c : Cell) : size c = .int ↔ safe c := by
  rcases c with ⟨k,b⟩
  cases b <;> cases k <;> simp [safe,size]

-- A sufficient check for a path starting in any safe state.
def stable : Op → Prop
  | .reset => False
  | .replace c => safe c
  | _ => True

theorem keep (a : safe c) (good : stable e) : safe (applyOp c e) := by
  cases e with
  | reset => contradiction
  | pass => exact a
  | replace => exact good
  | _ => exact .inl rfl

theorem path {ops : List Op} (good : ∀ e ∈ ops, stable e) (a : safe c) :
    safe (ops.foldl applyOp c) := by
  induction ops generalizing c with
  | nil => exact a
  | cons x xs ih =>
    exact ih (fun e m => good e (by simp [m])) (keep a (good x (by simp)))

-- Each entry starts with a fresh index operation. The previous block's
-- post-state is unrestricted. Events before the size observation are not.
inductive Visit : Cell → List Value → Cell → Prop where
  | done : Visit c [] c
  | next {pre post : List Op} :
    (∀ e ∈ pre, stable e) →
    Visit (post.foldl applyOp (pre.foldl applyOp (applyOp c .index))) rest last →
    Visit c (size (pre.foldl applyOp (applyOp c .index)) :: rest) last

theorem inside (run : Visit c vs last) : ∀ v ∈ vs, v = .int := by
  induction run with
  | done => simp
  | next ok _ ih =>
    intro v m
    rcases List.mem_cons.mp m with rfl|m
    · exact (criterion _).mpr (path ok (.inl rfl))
    · exact ih v m

example : Visit ⟨.grouped,false⟩ [] ⟨.grouped,false⟩ ∧
    size ⟨.grouped,false⟩ = .counts := ⟨.done,rfl⟩
example : size (applyOp (applyOp ⟨.grouped,false⟩ .index) .reset) = .counts := rfl
#print axioms refines
#print axioms inside
#print axioms criterion
end ThreadSize

namespace ThreadSize
open HydratorCalls
def check (initial : List Cell) (ops : List Op) :=
  !initial.isEmpty && initial.all fun c => size (ops.foldl applyOp c) == .int

theorem complete (initial : List Cell) (ops : List Op) :
    check initial ops = true ↔ initial ≠ [] ∧
      ∀ c ∈ initial, safe (ops.foldl applyOp c) := by
  simp only [check, Bool.and_eq_true_iff,List.all_eq_true,beq_iff_eq,criterion]
  cases initial <;> simp

def output (initial : List Cell) (ops : List Op) :=
  if check initial ops then some "() -> ::Integer" else none

theorem emitted (ok : output initial ops = some ty) (mem : c ∈ initial) :
    ty = "() -> ::Integer" ∧ size (ops.foldl applyOp c) = .int := by
  unfold output at ok
  split at ok
  · rename_i good
    cases ok
    exact ⟨rfl,(criterion _).mpr (((complete ..).mp good).2 c mem)⟩
  · contradiction
#print axioms emitted
end ThreadSize

open ThreadSize HydratorCalls
def main (args : List String) : IO Unit := do
  let states := [Kind.array,.plain,.grouped].flatMap fun k =>
    [Cell.mk k false,Cell.mk k true]
  let tests : List (String × List Op × Bool) :=
    [("before",[],false),("inside",[.index],true),("reset",[.index,.reset],false),
     ("reload",[.index,.reset,.length],true),("next",[.index,.reset,.index],true),
     ("replace",[.index,.replace ⟨.grouped,false⟩],false)]
  let mut text := ""
  for (key,ops,want) in tests do
    let ty := output states ops
    unless ty.isSome == want && (output [] ops).isNone do throw (IO.userError key)
    if let some t := ty then text := text ++ key ++ "\t" ++ t ++ "\n"
  IO.FS.writeFile (args.head! ++ "/thread_size.tsv") text
