import BlockFrameCore
namespace ForwardFrame
open BlockFrame
structure Target where
  name : String
  sites : List String
  deriving Lean.FromJson
structure Edge where
  label : String
  setup : List String
  targets : List Target
  deriving Lean.FromJson

def check (e : Edge) :=
  closed e.setup && !e.targets.isEmpty && e.targets.all (fun t => closed t.sites)

variable {B S V : Type}
-- Forwarding preserves the caller's block. State includes the receiver,
-- arguments and all externally visible state, but not the block register.
structure Sem (B S V : Type) where
  start : Machine B S (Target × S)
  body : String → Machine B S (V × S)
  finish : Target → V → S → V → S → Prop

inductive Normal (m : Sem B S V) (e : Edge) (b : B) : S → V → S → Prop where
  | apply : Run m.start e.setup b s (t,u) → t ∈ e.targets →
      Run (m.body t.name) t.sites b u (x,v) → m.finish t x v y w →
      Normal m e b s y w

theorem swapBlock {m : Sem B S V} {e b s y w} (ok : check e = true)
    (h : Normal m e b s y w) (other : B) : Normal m e other s y w := by
  simp only [check,Bool.and_eq_true,List.all_eq_true] at ok
  cases h with
  | apply start member body finish =>
    exact .apply (swap ok.1.1 start other) member (swap (ok.2 _ member) body other) finish

theorem transfer {m : Sem B S V} {e absent s} (ok : check e = true)
    (P : V → S → Prop) (base : ∀ y w, Normal m e absent s y w → P y w) :
    ∀ b y w, Normal m e b s y w → P y w :=
  fun _ y w h => base y w (swapBlock ok h absent)

#print axioms transfer
end ForwardFrame
open Lean ForwardFrame
def main (args : List String) : IO Unit := do
  let .ok es := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Edge)
    | throw (IO.userError "invalid edges")
  IO.println (toJson (es.map check)).compress
