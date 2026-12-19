import Lean.Data.Json
namespace BlockSummary

-- Finite successful iterations only. Exceptions and divergence produce no table.
variable {K V R : Type} [DecidableEq K]
def put (key : R → K) (step : R → Option V → V)
    (m : K → Option V) (r : R) (k : K) : Option V :=
  if k = key r then some (step r (m k)) else m k

def Bound (keys : K → Prop) (values : V → Prop) (m : K → Option V) :=
  ∀ k v, m k = some v → keys k ∧ values v

theorem fold_bound {keys : K → Prop} {values : V → Prop} {rows : R → Prop}
    {key : R → K} {step : R → Option V → V}
    (hk : ∀ r, rows r → keys (key r))
    (hv : ∀ r, rows r → ∀ old, (∀ x, old = some x → values x) → values (step r old))
    (rs : List R) (hr : ∀ r ∈ rs, rows r)
    (m : K → Option V) (hm : Bound keys values m) :
    Bound keys values (rs.foldl (put key step) m) := by
  induction rs generalizing m with
  | nil => exact hm
  | cons r rs ih =>
    apply ih (fun x hx => hr x (by simp [hx]))
    intro k v he
    have h := hr r (by simp)
    unfold put at he
    split at he
    · rename_i eq
      subst k
      cases he
      exact ⟨hk r h, hv r h _ (fun x hx => (hm _ x hx).2)⟩
    · exact hm k v he

theorem grouped {keys : K → Prop} {rows : R → Prop} {key : R → K}
    (hk : ∀ r, rows r → keys (key r)) (rs : List R) (hr : ∀ r ∈ rs, rows r) :
    Bound keys (fun xs : List R => ∀ x ∈ xs, rows x)
      (rs.foldl (put key (fun r old => old.getD [] ++ [r])) (fun _ => none)) := by
  apply fold_bound hk _ rs hr _ (by intro k v h; cases h)
  intro r h old ho x hx
  cases old with
  | none => simp at hx; exact hx ▸ h
  | some l =>
    simp at hx
    rcases hx with hx | hx
    · exact ho l rfl x hx
    · exact hx ▸ h

theorem overwrite {keys : K → Prop} {values : V → Prop} {rows : R → Prop}
    {key : R → K} {value : R → V}
    (hk : ∀ r, rows r → keys (key r)) (hv : ∀ r, rows r → values (value r))
    (rs : List R) (hr : ∀ r ∈ rs, rows r) :
    Bound keys values (rs.foldl (put key (fun r _ => value r)) (fun _ => none)) :=
  fold_bound hk (fun r h _ _ => hv r h) rs hr _ (by intro k v h; cases h)

-- Conditional input domains for ordinary callers. Nullable SQL keys remain nullable.
-- Direct indexing may miss, even if reason is NOT NULL.
theorem lookup {keys : K → Prop} {values : V → Prop} {m : K → Option V}
    (hm : Bound keys values m) (k : K) :
    m k = none ∨ ∃ v, m k = some v ∧ values v := by
  cases h : m k with
  | none => exact Or.inl rfl
  | some v => exact Or.inr ⟨v, rfl, (hm k v h).2⟩

def ids := "::Array[::Integer?]"
def recordType := "{ vote: ::Integer, reason: ::String }"
def table (nullable : Bool) (v : String) :=
  "::Hash[" ++ (if nullable then "::Integer?" else "::Integer") ++ ", " ++ v ++ "]"

def plans : List (Nat × List String × List String) :=
  [(556, ["hydrate_identity", "comment_inputs"], ["::Comment?", "::Comment?"]),
   (1122, ["blank"], ["bool"]),
   (1123, ["reason_literals", "merge", "hash_lookup"], ["::String?"]),
   (1087, ["comments", "pluck", "each", "default_false"], [ids, table true "bool"]),
   (1125, ["joins", "projection", "group_by"], [ids, table true "::Array[::Vote]"]),
   (1128, ["find_each", "story_id", "record"], [table false recordType]),
   (1131, ["each_with_object", "story_id", "record"], ["::Integer?", ids, table false recordType]),
   (1134, ["each_with_object", "projection", "record"], ["::Integer?", ids, table true recordType])]

end BlockSummary
#print axioms BlockSummary.lookup
#print axioms BlockSummary.grouped
#print axioms BlockSummary.overwrite
def main : IO Unit := IO.println (Lean.toJson BlockSummary.plans).compress
