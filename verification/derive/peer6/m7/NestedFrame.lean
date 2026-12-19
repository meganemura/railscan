import Body
open Body
namespace NestedFrame

-- Use the returned array's identity, not the name of the reader.
-- Record post-images at every committed update, including in rescues.
abbrev Heap := Nat → List V
structure Commit where
  target : Nat
  contents : List V

def write (h : Heap) (c : Commit) : Heap :=
  fun i => if i = c.target then c.contents else h i

def valid (p : V → Prop) (xs : List V) := ∀ x ∈ xs, p x

def preserved (p : V → Prop) (i : Nat) (h : Heap) (cs : List Commit) :=
  ∀ pre rest, cs = pre ++ rest → valid p (pre.foldl write h i)

theorem exactly :
    preserved p i h cs ↔ valid p (h i) ∧ ∀ c ∈ cs, i = c.target → valid p c.contents := by
  constructor
  · intro all
    refine ⟨all [] cs rfl,?_⟩
    intro c hc eq
    obtain ⟨before,after,rfl⟩ := List.append_of_mem hc
    have ok := all (before ++ [c]) after (by simp)
    simpa [List.foldl_append,write,eq] using ok
  · rintro ⟨init,steps⟩ pre rest rfl
    have ok : ∀ c ∈ pre, i = c.target → valid p c.contents :=
      fun c hc => steps c (List.mem_append.mpr (.inl hc))
    clear steps
    induction pre generalizing h with
    | nil => exact init
    | cons c tail ih =>
      apply ih
      · change valid p (if i = c.target then c.contents else h i)
        split
        · exact ok c (by simp) (by assumption)
        · exact init
      · exact fun x hx => ok x (by simp [hx])

def text (v : V) := ∃ s, v = .str s
example : ¬ preserved text 1 (fun _ => []) [⟨1,[.bool false]⟩,⟨1,[]⟩] := by
  intro h
  obtain ⟨_,eq⟩ := (exactly.mp h).2 ⟨1,[.bool false]⟩ (by simp) rfl (.bool false) (by simp)
  cases eq
#print axioms exactly
end NestedFrame
