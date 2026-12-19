import LobsterLoop
open LobsterLoop
namespace VoteState
inductive Event where
  | reload | saveOther | dirty | opaqueWrite
  deriving Lean.FromJson

def transfer : Cache → Event → Cache
  | _, .reload => .clean
  | c, .saveOther => c
  | .unknown, .dirty => .unknown
  | _, .dirty => .nullable
  | _, .opaqueWrite => .unknown

-- A cached read may still observe the old instance after saving another.
inductive Change : V → Event → V → Prop where
  | fresh : Change v .reload .text
  | old : Change v .saveOther v
  | saved : Change v .saveOther .text
  | edit : Change v .dirty .nil
  | keep : Change v .dirty v
  | arbitrary : Change v .opaqueWrite w

theorem step (r : Reader c v) (h : Change v e w) : Reader (transfer c e) w := by
  cases h with
  | fresh | saved => exact .stored
  | old => exact r
  | edit => cases c <;> apply Reader.dirty <;> simp [transfer]
  | keep =>
    cases r with
    | stored => exact .stored
    | dirty => cases c <;> apply Reader.dirty <;> simp [transfer]
    | unbounded => exact .unbounded
  | arbitrary => exact .unbounded

inductive Path : V → List Event → V → Prop where
  | empty : Path v [] v
  | next : Change v e u → Path u es w → Path v (e::es) w

theorem replay (r : Reader c v) (h : Path v es w) :
    Reader (es.foldl transfer c) w := by
  induction h generalizing c with
  | empty => exact r
  | next move _ ih => exact ih (step r move)
#print axioms replay
end VoteState
