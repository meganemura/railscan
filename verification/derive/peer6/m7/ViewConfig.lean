import Lean.Data.Json
namespace ViewConfig

inductive Tag where
  | absent | html4 | html5 | stringSet | other
  deriving DecidableEq
inductive Key where
  | sanitizer | tags | attrs | scrubber
  deriving DecidableEq
inductive Event where
  | write (k : Key) (t : Tag)
  | unknown (k : Key)

def initial : Key → Tag
  | .sanitizer => .html4
  | _ => .absent

def step (s : Key → Option Tag) : Event → Key → Option Tag
  | .write k t, j => if k = j then some t else s j
  | .unknown k, j => if k = j then none else s j

def Valid (s : Key → Option Tag) (real : Key → Tag) :=
  ∀ k t, s k = some t → real k = t

inductive Move (real : Key → Tag) : Event → (Key → Tag) → Prop
  | write k t : Move real (.write k t) (fun j => if k = j then t else real j)
  | unknown k t : Move real (.unknown k) (fun j => if k = j then t else real j)

inductive Run : (Key → Tag) → List Event → (Key → Tag) → Prop
  | stop x : Run x [] x
  | more {x y z e es} : Move x e y → Run y es z → Run x (e::es) z

theorem preserve {s x y e} (h : Valid s x) (m : Move x e y) :
    Valid (step s e) y := by
  intro j t eq
  cases m with
  | write k v =>
    by_cases same : k = j
    · simpa [step,same] using eq
    · simpa [same] using h j t (by simpa [step,same] using eq)
  | unknown k v =>
    by_cases same : k = j
    · simp [step,same] at eq
    · simpa [same] using h j t (by simpa [step,same] using eq)

theorem trace {s x y es} (h : Valid s x) (r : Run x es y) :
    Valid (es.foldl step s) y := by
  induction r generalizing s with
  | stop => exact h
  | more m _ ih => exact ih (preserve h m)

def result : Tag → String
  | .absent => "nil"
  | .html4 | .html5 => "::Rails::HTML::Sanitizer"
  | .stringSet => "::Set[::String]"
  | .other => ""

def getter (s : Key → Option Tag) (k : Key) := (s k).map result |>.getD ""

theorem read {es y k} (r : Run initial es y)
    (ok : getter (es.foldl step (some ∘ initial)) k ≠ "") :
    getter (es.foldl step (some ∘ initial)) k = result (y k) := by
  have h := trace (s := some ∘ initial) (by intro j t ht; simpa using ht) r
  unfold getter at *
  cases e : es.foldl step (some ∘ initial) k with
  | none => simp [e] at ok
  | some t => rw [h k t e]; rfl

def defaults (s : Key → Option Tag) (k : Key) : Option Tag :=
  match s k, s .sanitizer with
  | some .absent, some .html4 | some .absent, some .html5 => some .stringSet
  | some .absent, _ => none
  | v, _ => v

def snapshot (es : List Event) : List String :=
  let s := es.foldl step (some ∘ initial)
  [getter s .sanitizer,getter s .tags,getter s .attrs,getter s .scrubber,
    getter (defaults s) .tags,getter (defaults s) .attrs]
#print axioms read
end ViewConfig

namespace ViewConfig
-- For tags/attributes only, under ordinary Set[String] defaults and String extensions.
def effective (real : Key → Tag) (k : Key) : Tag :=
  match real k with
  | .absent => .stringSet
  | t => t

theorem fallback {s x} (v : Valid s x) : Valid (defaults s) (effective x) := by
  intro k t h
  unfold defaults at h
  cases hk : s k with
  | none => simp [hk] at h
  | some a =>
    unfold effective
    rw [v k a hk]
    cases a with
    | absent =>
      cases hs : s .sanitizer with
      | none => simp [hk,hs] at h
      | some b => cases b <;> simp [hk,hs] at h <;> exact h
    | _ => simp [hk] at h; exact h

example : snapshot [.unknown .sanitizer] = ["","nil","nil","nil","",""] := by decide
example : snapshot [.unknown .tags,.write .tags .absent] = snapshot [] := by decide
#print axioms fallback
end ViewConfig
open ViewConfig

def main : IO Unit := do
  let cases : List (List Event) := [[],[.write .sanitizer .html5],[.unknown .tags],
    [.unknown .sanitizer],[.unknown .tags,.write .tags .absent]]
  IO.println (Lean.toJson (cases.map snapshot)).compress
