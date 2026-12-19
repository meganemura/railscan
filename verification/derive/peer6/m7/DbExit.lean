namespace DbExit
inductive Tag where
  | int | str | flag | float | zone | time | null | other
  deriving DecidableEq, Repr
inductive Codec where
  | integer | text | boolean | real | date
  deriving DecidableEq
def input : Codec → Tag
  | .integer => .int
  | .text => .str
  | .boolean => .flag
  | .real => .float
  | .date => .zone

def output (c : Codec) : List Tag :=
  [.null, input c] ++ (if c = .date then [.time] else [])

-- Public protocol restricted to canonical cast values and ordinary time conversion.
inductive Encode (c : Codec) : Tag → Tag → Prop
  | keep (x) : x = .null ∨ x = input c → Encode c x x
  | utc : c = .date → Encode c .zone .time

theorem encoded {c x y} (e : Encode c x y) : y ∈ output c := by
  cases e with
  | keep x hx => rcases hx with h | h <;> simp [output,h]
  | utc hc => simp [output,hc]

structure Cell where
  cast : Tag
  cache : Option Tag
def Valid (c : Codec) (s : Cell) :=
  (s.cast = .null ∨ s.cast = input c) ∧ ∀ t, s.cache = some t → t ∈ output c

inductive Step (c : Codec) : Cell → Option Tag → Cell → Prop
  | write (s x) : x = .null ∨ x = input c → Step c s none ⟨x,none⟩
  | reuse (x y) : Step c ⟨x,some y⟩ (some y) ⟨x,some y⟩
  | refresh (s y) : Encode c s.cast y → Step c s (some y) ⟨s.cast,some y⟩

theorem safe {c s r s'} (h : Valid c s) (e : Step c s r s') :
    Valid c s' ∧ ∀ t, r = some t → t ∈ output c := by
  cases e with
  | write s x hx => simp [Valid, hx]
  | reuse x y => exact ⟨h, h.2⟩
  | refresh s y enc =>
    have hy := encoded enc
    simp [Valid, h.1, hy]

inductive Run (c : Codec) : Cell → List (Option Tag) → Cell → Prop
  | stop (s) : Run c s [] s
  | next {s u v r rs} : Step c s r u → Run c u rs v → Run c s (r :: rs) v

theorem normal {c s rs v} (h : Valid c s) (e : Run c s rs v) :
    Valid c v ∧ ∀ t, some t ∈ rs → t ∈ output c := by
  induction e with
  | stop => simp [h]
  | next step _ ih =>
    obtain ⟨hu,hr⟩ := safe h step
    obtain ⟨hv,ht⟩ := ih hu
    refine ⟨hv, fun t hm => ?_⟩
    rcases List.mem_cons.mp hm with eq | tail
    · exact hr t eq.symm
    · exact ht t tail

example : Step .integer ⟨.int,some .str⟩ (some .str) ⟨.int,some .str⟩ ∧
    Tag.str ∉ output .integer := ⟨.reuse _ _, by decide⟩
#print axioms normal
-- A normal adapter exit precedes the primitive codec. The payload tag
-- represents a value in the selected JSON coder domain.
inductive Adapt : Codec → Tag → Tag → Prop
  | missing (c) : Adapt c .null .null
  | enumString : Adapt .text .str .str
  | enumOrdinal : Adapt .integer .str .int
  | json : Adapt .text .other .str
  | defaultNull : Adapt .text .other .null

theorem adapterWrite {c x y} (a : Adapt c x y) (s : Cell) :
    Step c s none ⟨y,none⟩ := by
  apply Step.write
  cases a <;> simp [input]

theorem composed {c x y s rs v} (h : Valid c s) (a : Adapt c x y)
    (e : Run c ⟨y,none⟩ rs v) : ∀ t, some t ∈ rs → t ∈ output c :=
  (normal h (.next (adapterWrite a s) e)).2 |> fun f t ht => f t (List.mem_cons_of_mem _ ht)
#print axioms composed
end DbExit
