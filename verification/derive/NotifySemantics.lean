import Lean
namespace Notify

-- A state records the current nominal typing predicate on object identities.
-- A callback may update the heap and raise. Only normal iterations continue.
variable {Obj Heap : Type}
inductive Each (callback : Heap → Obj → Heap → Prop) :
    Heap → List Obj → Heap → Prop
| stop (h) : Each callback h [] h
| more {h mid last x xs} : callback h x mid → Each callback mid xs last →
    Each callback h (x :: xs) last

def Users (user : Heap → Obj → Prop) (h : Heap) (xs : List Obj) :=
  ∀ x ∈ xs, user h x

theorem preserved {callback : Heap → Obj → Heap → Prop}
    {user : Heap → Obj → Prop}
    (stable : ∀ h x h', callback h x h' → ∀ u, user h u → user h' u)
    {h xs last} (run : Each callback h xs last) :
    ∀ u, user h u → user last u := by
  induction run with
  | stop => exact fun _ hu => hu
  | more step _ ih => exact fun u hu => ih u (stable _ _ _ step u hu)

-- Normal select/reject, followed by each. The array identity and enumeration
-- are stable. The two masks can reflect arbitrary earlier state changes.
inductive Normal (callback : Heap → Obj → Heap → Prop) :
    Heap → List Obj → Heap → List Obj → Prop
| finish {h xs last} (keep drop : Obj → Bool)
    (run : Each callback h ((xs.filter keep).filter (fun x => !drop x)) last) :
    Normal callback h xs last ((xs.filter keep).filter (fun x => !drop x))

theorem array_sound {callback : Heap → Obj → Heap → Prop}
    {user : Heap → Obj → Prop}
    (stable : ∀ h x h', callback h x h' → ∀ u, user h u → user h' u)
    {h xs last ys} (input : Users user h xs)
    (run : Normal callback h xs last ys) : Users user last ys := by
  cases run with
  | finish keep drop steps =>
    intro u hu
    exact preserved stable steps u (input u (List.mem_filter.mp (List.mem_filter.mp hu).1).1)

-- Without class preservation even a one-element input is insufficient.
example : ∃ ys, Normal (fun (_ : Bool) (_ : Nat) h' => h' = false) true [0] false ys ∧
    ¬ Users (fun h _ => h = true) false ys := by
  refine ⟨[0], ?_, by simp [Users]⟩
  exact Normal.finish (xs := [0]) (fun _ => true) (fun _ => false)
    (.more (mid := false) rfl (.stop _))
end Notify
#print axioms Notify.array_sound

namespace Notify
structure Signature where
  owner : String
  name : String
  args : List String
  result : String
deriving Lean.FromJson

def supported (s : Signature) : Bool :=
  s.owner == "::NotifyCommentJob" && s.args == ["::Comment"] &&
  ["deliver_mention_notifications","deliver_reply_notifications"].contains s.name &&
  s.result == "::Array[::User]"

def denotes {O H : Type} (user : H → O → Prop) (h : H) (ys : List O) (rbs : String) :=
  rbs = "::Array[::User]" ∧ Users user h ys

-- Inputs and dispatch justify the Normal simulation, not supplied by a
-- successful parse. Only these two direct tails are checked here.
theorem rbs_sound {O H : Type} {callback : H → O → H → Prop}
    {user : H → O → Prop} {s : Signature} (ok : supported s = true)
    (stable : ∀ h x h', callback h x h' → ∀ u, user h u → user h' u)
    {h xs last ys} (input : Users user h xs)
    (run : Normal callback h xs last ys) : denotes user last ys s.result := by
  simp [supported] at ok
  exact ⟨ok.2, array_sound stable input run⟩
end Notify
open Lean Notify
#print axioms rbs_sound
def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Json.parse (← IO.FS.readFile args.head!))
  let xs ← IO.ofExcept (fromJson? (α := List Signature) json)
  IO.println (toJson (xs.map supported)).compress
