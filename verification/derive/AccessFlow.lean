import Lean.Data.Json
namespace AccessFlow

inductive Access where
| visible | hidden | family
deriving DecidableEq

structure Source where
  marks : List String
  singleton : Bool
  init : Bool
  suffix : List String
  actual : String
deriving Lean.FromJson

def parse : String → Option Access
| "public" => some .visible
| "private" => some .hidden
| "protected" => some .family
| _ => none

def spelling : Access → String
| .visible => "public"
| .hidden => "private"
| .family => "protected"

def last (s : List Access) (d : Access) := s.getLast?.getD d

def infer (r : Source) : Option Access := do
  let marks ← r.marks.mapM parse
  let changes ← r.suffix.mapM parse
  let initial := if r.singleton then Access.visible else
    if r.init then Access.hidden else last marks .visible
  return last changes initial

inductive Steps : Access → List Access → Access → Prop
| done (a) : Steps a [] a
| change {a b rest z} : Steps b rest z → Steps a (b::rest) z

theorem compute {a xs z} (h : Steps a xs z) : last xs a = z := by
  induction h with
  | done => rfl
  | @change a b rest z _ ih =>
    cases rest with
    | nil => exact ih
    | cons x xs => simp [last,List.getLast?_eq_some_getLast] at ih ⊢; exact ih

def accept (r : Source) := match infer r with
| some .visible => r.actual == "public"
| some .hidden => r.actual == "private"
| _ => false

theorem preserves {r} (h : accept r = true) : parse r.actual = infer r := by
  unfold accept at h
  split at h <;> simp_all [parse]

theorem scope_sound {r : Source} {ms cs m z}
    (m1 : r.marks.mapM parse = some ms) (m2 : r.suffix.mapM parse = some cs)
    (pre : Steps .visible ms m)
    (post : Steps (if r.singleton then .visible else if r.init then .hidden else m) cs z)
    (h : accept r = true) : parse r.actual = some z := by
  rw [preserves h]
  simp [infer,m1,m2,compute pre,compute post]

end AccessFlow
#print axioms AccessFlow.scope_sound
open AccessFlow
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok rows := Lean.Json.parse data >>= Lean.fromJson? (α := List Source)
    | throw (IO.userError "bad evidence")
  if args.length == 1 && !(rows.all accept) then throw (IO.userError "visibility mismatch")
  IO.println (Lean.toJson (rows.map fun r => (infer r).map spelling)).compress
