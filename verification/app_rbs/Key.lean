namespace AppRBS.Key

-- The class tag of the object says nothing about a singleton override.
inductive Value where
  | integer | null | foreign
  deriving DecidableEq
inductive Ty where
  | integer | optional | hold
  deriving DecidableEq

def accepts : Ty → Value → Bool
  | .integer, v => v == .integer
  | .optional, v => v != .foreign
  | .hold, _ => true

-- Supported receiver worlds include both a stored column and every
-- nonstandard reader result. Unknown readers cannot be dropped.
inductive Reader where
  | standard
  | replacement (value : Value)
  | unknown
  deriving DecidableEq

structure World where
  present : Bool
  reader : Reader

def returns (w : World) : List Value :=
  match w.reader with
  | .standard => [if w.present then .integer else .null]
  | .replacement v => [v]
  | .unknown => [.integer,.null,.foreign]

-- Demand exactness for a typed answer, including witnesses for both
-- alternatives of a nullable claim. A hold asserts nothing.
def infer (xs : List World) :=
  let vs := xs.flatMap returns
  if !vs.contains .integer || vs.contains .foreign then Ty.hold
  else if vs.contains .null then Ty.optional else Ty.integer

theorem exact {xs} (typed : infer xs ≠ .hold) (v : Value) :
    accepts (infer xs) v = true ↔ ∃ w ∈ xs, v ∈ returns w := by
  rw [← List.mem_flatMap]
  unfold infer at *
  generalize xs.flatMap returns = vs at *
  by_cases i : Value.integer ∈ vs
  · by_cases f : Value.foreign ∈ vs
    · simp [f] at typed
    · by_cases n : Value.null ∈ vs <;> cases v <;> simp [accepts,i,f,n]
  · simp [i] at typed

theorem unknown {xs : List World} {b} (h : World.mk b .unknown ∈ xs) :
    infer xs = .hold := by
  have he : Value.foreign ∈ xs.flatMap returns :=
    List.mem_flatMap.mpr ⟨_,h,by simp [returns]⟩
  simp [infer,he]

example : infer [⟨true,.standard⟩] = .integer ∧
    infer [⟨true,.standard⟩,⟨false,.standard⟩] = .optional ∧
    infer [⟨true,.replacement .foreign⟩] = .hold := by decide +kernel

#print axioms exact
#print axioms unknown
end AppRBS.Key
