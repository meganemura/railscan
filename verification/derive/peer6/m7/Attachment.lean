import Lean.Data.Json
namespace Attachment

def one := "::ActiveStorage::Attached::One"
def create := "::ActiveStorage::Attached::Changes::CreateOne"
def delete := "::ActiveStorage::Attached::Changes::DeleteOne"
def upload := "::ActionDispatch::Http::UploadedFile"

structure Contract where
  getter : String
  input : List String
  output : List String
  deriving Lean.FromJson

def check (c : Contract) :=
  c.getter == one && c.input == [upload,"nil"] && c.output == [create,delete]

-- The cache is private to an instance. A setter updates the pending
-- change independently of the reader's proxy.
structure State where
  cached : Option String
  pending : Option String

def good (s : State) :=
  (∀ k, s.cached = some k → k = one) ∧
  (∀ k, s.pending = some k → k ∈ [create,delete])

inductive Step : State → String → String → State → Prop where
  | read : Step s "read" (s.cached.getD one) {s with cached:=some (s.cached.getD one)}
  | add : Step s upload create {s with pending:=some create}
  | drop : Step s "nil" delete {s with pending:=some delete}

def allows (c : Contract) (op v : String) :=
  (op = "read" ∧ v = c.getter) ∨ (op ∈ c.input ∧ v ∈ c.output)

theorem sound (ok : check c = true) (h : good s) (ev : Step s op v t) :
    good t ∧ allows c op v := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  have get : s.cached.getD one = one := by
    cases e : s.cached with
    | none => rfl
    | some x => exact h.1 _ e
  unfold allows
  rw [ok.1.1,ok.1.2,ok.2]
  cases ev <;> simp_all [good]

inductive Trace : State → List (String × String) → State → Prop where
  | empty : Trace s [] s
  | next : Step s k v m → Trace m xs t → Trace s ((k,v)::xs) t

theorem history (ok : check c = true) (h : good s) (ev : Trace s xs t) :
    good t ∧ ∀ p ∈ xs, allows c p.1 p.2 := by
  induction ev with
  | empty => simp [h]
  | next step _ ih =>
    have z := sound ok h step
    obtain ⟨fin,rest⟩ := ih z.1
    exact ⟨fin,fun _ m => by rcases List.mem_cons.mp m with rfl|old; exact z.2; exact rest _ old⟩

#print axioms history
end Attachment
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Attachment.Contract)
    | throw (IO.userError "invalid attachment")
  IO.println (toJson (rows.map Attachment.check)).compress
