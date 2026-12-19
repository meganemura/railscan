import Lean
import CacheThrough
open CacheThrough
namespace ThroughControl

inductive Action where
  | next (tag : Tag)
  | jump (tag : Tag)
  | textJump

inductive Result where
  | raw (v : Value)
  | text

inductive Call : Action → Cell → Result → Cell → Prop where
  | hit (a n) : Call a (some n) (.raw ⟨.int,n⟩) (some n)
  | next {p : Write} (write : p mid v last) :
      Call (.next v.tag) none (.raw v) last
  | jump (v : Value) (mid) : Call (.jump v.tag) none (.raw v) mid
  | text (mid) : Call .textJump none .text mid

def integer : Action → Bool
  | .next .int | .jump .int => true
  | _ => false

def accepts : Result → Prop
  | .raw v => v.tag = .int
  | .text => False

theorem exactCheck (a : Action) :
    integer a = true ↔ ∀ s r t, Call a s r t → accepts r := by
  constructor
  · intro h s r t c
    cases c with
    | hit => rfl
    | text => contradiction
    | @jump v mid => cases v with | mk k n => cases k <;> first | rfl | contradiction
    | @next mid v last p w => cases v with | mk k n => cases k <;> first | rfl | contradiction
  · intro h
    cases a with
    | next k =>
      have e : k = .int := h _ _ _ (.next (p := fun _ _ _ => True)
        (mid := none) (last := none) (v := ⟨k,0⟩) trivial)
      rw [e]; rfl
    | jump k =>
      have e : k = .int := h _ _ _ (.jump ⟨k,0⟩ none)
      rw [e]; rfl
    | textJump => exact False.elim (h _ _ _ (.text none))

#print axioms exactCheck
end ThroughControl

open ThroughControl

def decode : String → Option Action
  | "break:text" => some .textJump
  | "break:int" => some (.jump .int)
  | "break:nil" => some (.jump .absent)
  | "next:int" => some (.next .int)
  | "next:nil" => some (.next .absent)
  | _ => none

def main (args : List String) : IO Unit :=
  IO.println (Lean.toJson (args.map (fun a => (decode a).map integer))).compress
