import Lean.Data.Json
namespace CallbackState

inductive Op where
  | book | leaf | preserve | unknown
  deriving Lean.FromJson

structure State where
  book : Bool
  leaf : Bool
  deriving Lean.ToJson

def step (s : State) : Op → State
  | .book => {s with book := true}
  | .leaf => {s with leaf := s.book}
  | .preserve => s
  | .unknown => ⟨false,false⟩

structure Store (V : Type) where
  book : V
  leaf : V

def Valid (B L : V → Prop) (s : State) (v : Store V) :=
  (s.book = true → B v.book) ∧ (s.leaf = true → L v.leaf)

inductive Effect (B L : V → Prop) : Store V → Op → Store V → Prop where
  | loadBook : B b → Effect B L v .book {v with book := b}
  | loadLeaf : (B v.book → L l) → Effect B L v .leaf {v with leaf := l}
  | preserve : Effect B L v .preserve v
  | unknown : Effect B L v .unknown w

theorem one (h : Valid B L s v) (e : Effect B L v op w) : Valid B L (step s op) w := by
  cases e with
  | loadBook hb => exact ⟨fun _ => hb,h.2⟩
  | loadLeaf hl => exact ⟨h.1,fun x => hl (h.1 x)⟩
  | preserve => exact h
  | unknown => simp [Valid,step]

inductive Run (B L : V → Prop) : Store V → List Op → Store V → Prop where
  | done : Run B L s [] s
  | more : Effect B L v op w → Run B L w ops u → Run B L v (op::ops) u

theorem sound (run : Run B L v ops w) (init : Valid B L s v) :
    Valid B L (ops.foldl step s) w := by
  induction run generalizing s with
  | done => exact init
  | more e _ ih => exact ih (one init e)

def infer (ops : List Op) := ops.foldl step ⟨false,false⟩

theorem reached (run : Run B L v ops w) : Valid B L (infer ops) w :=
  sound run (by simp [Valid])

#print axioms reached
end CallbackState

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List (List CallbackState.Op)))
  IO.println (Lean.toJson (cases.map CallbackState.infer)).compress
