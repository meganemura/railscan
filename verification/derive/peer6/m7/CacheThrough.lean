namespace CacheThrough

inductive Tag where
  | int | float | absent
  deriving DecidableEq

-- The payload is immaterial to the tag, but hit and miss preserve identity.
structure Value where
  tag : Tag
  payload : Nat

abbrev Cell := Option Nat
abbrev Block := Cell → Value → Cell → Prop
abbrev Write := Cell → Value → Cell → Prop

inductive Normal (yieldProc : Block) (put : Write) : Cell → Value → Cell → Prop
  | hit (n) : Normal yieldProc put (some n) ⟨.int,n⟩ (some n)
  | miss {v mid last} : yieldProc none v mid → put mid v last →
      Normal yieldProc put none v last

def upper (a : List Tag) := Tag.int :: a

theorem sound {a : List Tag} {b : Block} {p : Write} {s t : Cell} {v : Value}
    (typed : ∀ i w j, b i w j → w.tag ∈ a)
    (run : Normal b p s v t) : v.tag ∈ upper a := by
  cases run with
  | hit => exact List.Mem.head _
  | miss h _ => exact List.Mem.tail _ (typed _ _ _ h)

-- Least uniform bound over admissible blocks and unconstrained successful writes.
theorem least {a r : List Tag}
    (safe : ∀ (b : Block) (p : Write) (s : Cell) (v : Value) (t : Cell),
      (∀ i w j, b i w j → w.tag ∈ a) → Normal b p s v t → v.tag ∈ r) :
    upper a ⊆ r := by
  intro k hk
  let b : Block := fun _ w _ => w.tag ∈ a
  let p : Write := fun _ _ _ => True
  cases hk with
  | head => exact safe b p _ _ _ (fun _ _ _ h => h) (.hit 0)
  | tail _ h =>
    exact safe b p none ⟨k,0⟩ none (fun _ _ _ h => h) (.miss (mid := none) h trivial)

#print axioms sound
#print axioms least
end CacheThrough

open CacheThrough
def label : Tag → String
  | .int => "::Integer"
  | .float => "::Float"
  | .absent => "nil"

def render (xs : List Tag) : String :=
  match xs.eraseDups with
  | [.int,.absent] => "::Integer?"
  | [k] => label k
  | ks => "(" ++ String.intercalate " | " (ks.map label) ++ ")"

def main : IO Unit := do
  let domains : List (List Tag) :=
    [[.int],[.absent],[.float],[.int,.absent],[.int,.float],[.int,.float,.absent]]
  for a in domains do
    IO.println s!"(::String) \{ (::Proc) -> {render a} } -> {render (upper a)}"
