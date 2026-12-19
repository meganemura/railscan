import Lean.Data.Json
namespace Containers
open Lean

-- Ruby JSON.parse plus array wrapping (not Kernel.Array for an object).
def wrap : Json → List Json
  | .arr xs => xs.toList
  | x => [x]

theorem notDropped : wrap Json.null = [Json.null] := rfl

-- A successful execution supplies the normalized and constructed values.
-- The callback premises are required on the elements actually reached.
theorem build {α β γ : Type} {xs : List α} {normalize : α → Option β}
    {make : β → γ} {input : α → Prop} {entry : β → Prop} {output : γ → Prop}
    (src : ∀ x ∈ xs, input x)
    (step : ∀ x y, input x → normalize x = some y → entry y)
    (new : ∀ y, entry y → output (make y)) :
    ∀ z ∈ (xs.filterMap normalize).map make, output z := by
  intro z member
  obtain ⟨y,hy,rfl⟩ := List.mem_map.mp member
  obtain ⟨x,hx,eq⟩ := List.mem_filterMap.mp hy
  exact new y (step x y (src x hx) eq)

inductive Score where
  | integral (x : Int)
  | decimal (x : Float)
  deriving Repr

def gap : Score → Score
  | .integral i => .integral (i-1)
  | .decimal x => .decimal (x-1)

def first (minimum : Option Float) :=
  let after := (minimum.map Score.decimal).getD (.integral 2)
  (gap after,after)

theorem empty : first none = (.integral 1,.integral 2) := rfl

-- No synthetic value on an empty maximum: the normal continuation needs
-- either the plucked value or a successful fallback.
def later (rows : List Float) (maximum : Option Float) (count : Nat) :=
  (rows.head?.orElse fun _ => maximum).map fun before =>
    (Score.decimal before, Score.decimal (rows[1]?.getD (before + Float.ofNat (count+1))))

theorem missing (n : Nat) : later [] none n = none := rfl

theorem laterNormal (ok : later xs m n = some pair) :
    ∃ x y, pair = (.decimal x,.decimal y) := by
  unfold later at ok
  obtain ⟨x,_,rfl⟩ := Option.map_eq_some_iff.mp ok
  exact ⟨_,_,rfl⟩
#print axioms build
#print axioms laterNormal
end Containers
