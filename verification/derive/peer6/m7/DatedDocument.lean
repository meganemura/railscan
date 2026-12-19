import Lean.Data.Json
namespace DatedDocument
-- String-keyed documents only. Object order is immaterial for membership.
inductive Scalar where
  | nil | flag (b : Bool) | text (s : String) | integral (i : Int) | real (x : Float)
inductive Temporal where
  | date | dateTime | time | zoned
inductive Value where
  | atom (s : Scalar)
  | temporal (kind : Temporal)
  | array (xs : List Value)
  | object (kv : List (String × Value))

inductive InDomain (dates : Bool) : Value → Prop
  | atom : InDomain dates (.atom x)
  | temporal : dates = true → InDomain dates (.temporal k)
  | array : (∀ x ∈ xs, InDomain dates x) → InDomain dates (.array xs)
  | object : (∀ p ∈ kv, InDomain dates p.2) → InDomain dates (.object kv)

theorem widen (h : InDomain b x) : InDomain true x := by
  induction h with
  | atom => exact .atom
  | temporal => exact .temporal rfl
  | array _ ih => exact .array ih
  | object _ ih => exact .object ih

def wrap : Value → List Value
  | .array xs => xs
  | x => [x]

-- Some means successful ENV decode, including false and null.
def choose (env : Option Value) (db : Value) :=
  match env with
  | some x => Value.array (wrap x)
  | none => db

theorem envOnly (ok : InDomain false x) : InDomain false (choose (some x) db) := by
  apply InDomain.array
  cases x <;> simp [wrap] <;> try exact ok
  cases ok with | array h => exact h

theorem chosen (source : ∀ x, env = some x → InDomain false x)
    (fallback : env = none → InDomain true db) : InDomain true (choose env db) := by
  cases env with
  | none => exact fallback rfl
  | some x => exact widen (envOnly (source x rfl))

-- Temporal conversion can expand to a variable-length list. Require a
-- separate API bound for all its elements, not a singleton approximation.
def coerce (convert : Temporal → List Value) : Value → List Value
  | .atom .nil => []
  | .atom x => [.atom x]
  | .temporal k => convert k
  | .array xs => xs
  | .object kv => kv.map fun (k,v) => .array [.atom (.text k),v]

theorem elements (api : ∀ k v, v ∈ convert k → InDomain true v)
    (ok : InDomain b x) (mem : y ∈ coerce convert x) : InDomain b y := by
  cases ok with
  | @atom x =>
    cases x <;> simp [coerce] at mem <;> subst y <;> exact .atom
  | temporal eq => subst b; exact api _ _ mem
  | array h => exact h y mem
  | object h =>
    obtain ⟨⟨k,v⟩,inside,rfl⟩ := List.mem_map.mp mem
    apply InDomain.array
    intro z hz
    simp at hz
    rcases hz with rfl|rfl
    · exact .atom
    · exact h _ inside

theorem field (ok : InDomain b (.object kv)) (mem : (k,v) ∈ kv) :
    InDomain b v := by
  cases ok with | object h => exact h _ mem

example : ¬ InDomain false (.array [.temporal .date]) := by
  intro h
  cases h with
  | array all => cases all _ (List.mem_cons_self) with
    | temporal e => cases e
#print axioms chosen
#print axioms elements
#print axioms field
end DatedDocument

namespace DatedDocument
structure Layout where
  plain : List String
  dated : List String
  inputs : List (Nat × String)
  deriving Lean.FromJson, DecidableEq

def grammar (name : String) (extra : List String) :=
  ["nil","bool","::String","::Integer","::Float"] ++ extra ++
  ["::Array[" ++ name ++ "]","::Hash[::String, " ++ name ++ "]"]

def expected : Layout :=
  ⟨grammar "::oauth_json_value" [],
   grammar "::persisted_document" ["::Date","::DateTime","::Time","::ActiveSupport::TimeWithZone"],
   [(306,"::persisted_document"),(309,"::persisted_document"),(315,"::persisted_document"),
    (320,"::Array[::oauth_json_value]?"),(323,"[ ::String?, ::persisted_document ]")]⟩

def check (d : Layout) := decide (d = expected)

theorem normalizeEntry (checked : check d = true)
    (source : ∀ x, env = some x → InDomain false x)
    (fallback : env = none → InDomain true db)
    (api : ∀ k v, v ∈ convert k → InDomain true v)
    (mem : y ∈ coerce convert (choose env db)) :
    (315,"::persisted_document") ∈ d.inputs ∧ InDomain true y := by
  have eq : d = expected := of_decide_eq_true checked
  subst d
  exact ⟨by decide, elements api (chosen source fallback) mem⟩
#print axioms normalizeEntry
end DatedDocument

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List DatedDocument.Layout))
  IO.println (Lean.toJson (cs.map DatedDocument.check)).compress
