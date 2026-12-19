import Lean.Data.Json
namespace SignedInput
open Lean

inductive Value where
  | text (s : String)
  | other

def Fits (v : Value) := ∃ s, v = .text s

structure Message where
  purpose : String
  payload : Value

def Ledger (xs : List Message) :=
  ∀ m ∈ xs, m.purpose = "qr_code" → Fits m.payload

inductive Issue : List Message → List Message → Prop
  | link : Issue xs (⟨"qr_code",.text url⟩ :: xs)
  | unrelated (h : p ≠ "qr_code") : Issue xs (⟨p,v⟩ :: xs)

theorem preserve (h : Ledger xs) (act : Issue xs ys) : Ledger ys := by
  intro m member purpose
  cases act with
  | link =>
    rcases List.mem_cons.mp member with rfl | rest
    · exact ⟨_,rfl⟩
    · exact h m rest purpose
  | unrelated ne =>
    rcases List.mem_cons.mp member with rfl | rest
    · exact False.elim (ne purpose)
    · exact h m rest purpose

structure Contract where
  ctor : List String
  reader : List String
  deriving FromJson

def check (c : Contract) :=
  c.ctor == ["(::String url) ?{ (?) -> untyped } -> ::QrCodeLink"] &&
  c.reader == ["() ?{ (?) -> untyped } -> ::String"]

inductive Input (xs : List Message) : Value → Prop
  | direct : Input xs (.text url)
  | verified (found : Message.mk "qr_code" payload ∈ xs) : Input xs payload

-- Constructor assignment and an unchanged reader preserve the argument.
theorem read (ok : check c = true) (ledger : Ledger xs) (input : Input xs v)
    (assign : field = v) (stable : result = field) :
    Fits result ∧ c.reader = ["() ?{ (?) -> untyped } -> ::String"] := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨?_,ok.2⟩
  rw [stable,assign]
  cases input with
  | direct => exact ⟨_,rfl⟩
  | verified found => exact ledger _ found rfl

theorem mixed :
    ∃ xs v, Input xs v ∧ ¬ Fits v := by
  refine ⟨[⟨"qr_code",.other⟩],.other,.verified (by simp),?_⟩
  simp [Fits]
#print axioms preserve
#print axioms read
#print axioms mixed
theorem necessary : Ledger xs ↔ ∀ v, Input xs v → Fits v := by
  constructor
  · intro h v hv
    cases hv with
    | direct => exact ⟨_,rfl⟩
    | verified found => exact h _ found rfl
  · intro all m member hp
    obtain ⟨purpose,payload⟩ := m
    change purpose = "qr_code" at hp
    subst purpose
    exact all payload (.verified member)
#print axioms necessary
end SignedInput
open Lean

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List SignedInput.Contract)
    | throw (IO.userError "bad contracts")
  IO.println (toJson (rows.map SignedInput.check)).compress
