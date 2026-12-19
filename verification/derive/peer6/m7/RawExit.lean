import DbExit
namespace RawExit

inductive Atom where
  | int | str | flag | float | zone | time | null | sym | other
  deriving DecidableEq
def raw : DbExit.Tag → Atom
  | .int => .int
  | .str => .str
  | .flag => .flag
  | .float => .float
  | .zone => .zone
  | .time => .time
  | .null => .null
  | .other => .other

structure Profile where
  codec : DbExit.Codec
  sqlite : List Atom
  writes : List Atom

def bound (p : Profile) := p.sqlite ++ p.writes ++ (DbExit.output p.codec).map raw

inductive Event where
  | load (v : Atom)
  | assign (v : Atom)
  | persist (v : DbExit.Tag)
  | inspect

inductive Step (p : Profile) : Atom → Event → Atom → Prop
  | load s t : t ∈ p.sqlite → Step p s (.load t) t
  | assign s t : t ∈ p.writes → Step p s (.assign t) t
  | persist s v : v ∈ DbExit.output p.codec → Step p s (.persist v) (raw v)
  | inspect s : Step p s .inspect s

theorem serial {p : Profile} {s rs post v} (prev : Atom)
    (valid : DbExit.Valid p.codec s) (run : DbExit.Run p.codec s rs post)
    (observed : some v ∈ rs) : Step p prev (.persist v) (raw v) :=
  .persist _ _ ((DbExit.normal valid run).2 v observed)

theorem safe {p s e t} (h : s ∈ bound p) (step : Step p s e t) : t ∈ bound p := by
  cases step with
  | load _ h => simp [bound,h]
  | assign _ h => simp [bound,h]
  | persist _ h => exact List.mem_append_right _ (List.mem_map_of_mem h)
  | inspect => exact h

inductive Run (p : Profile) : Atom → List Event → Atom → Prop
  | stop s : Run p s [] s
  | next {s u v e es} : Step p s e u → Run p u es v → Run p s (e::es) v

theorem normal {p s es t} {rbs : List Atom} (h : s ∈ bound p)
    (r : Run p s es t) (covers : ∀ x ∈ bound p, x ∈ rbs) : t ∈ rbs := by
  induction r with
  | stop => exact covers _ h
  | next step _ ih => exact ih (safe h step)

example : let p : Profile := ⟨.integer,[.int],[.int,.str]⟩
          Step p .int (.assign .str) .str ∧ Atom.str ∉ [Atom.int,.null] :=
  ⟨.assign _ _ (by decide), by decide⟩
#print axioms serial
#print axioms normal
end RawExit
