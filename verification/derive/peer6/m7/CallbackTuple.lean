import Lean.Data.Json
open Lean
namespace CallbackTuple

structure Row where
  env : List (String × String)
  callback : List String
  headers : List (String × String)
  output : List String
  deriving FromJson

def check (r : Row) :=
  r.env == [("REQUEST_METHOD","::String"),("PATH_INFO","::String")] &&
  r.callback == ["::Integer","headers","::Array[::String]"] &&
  r.headers == [("content-type","::String")] && r.output == r.callback

inductive Value where
  | text (s : String)
  | number (n : Int)
  | fields (h : List (String × Value))
  | list (vs : List Value)

def Has : Value → String → Prop
  | .text _, "::String" => True
  | .number _, "::Integer" => True
  | .list vs, "::Array[::String]" => ∀ x ∈ vs, ∃ s, x = .text s
  | _, _ => False

def Response (r : Row) (ts : List String) (xs : List Value) :=
  ∃ code h body, xs = [code,.fields h,body] ∧
    ∃ a b, ts = [a,"headers",b] ∧ Has code a ∧ Has body b ∧
      ∀ k ty, (k,ty) ∈ r.headers → ∃ v, (k,v) ∈ h ∧ Has v ty

def triple (s : String) : List Value :=
  [.number 200,.fields [("content-type",.text s)],.list [.text ""]]

theorem lambda (ok : check r = true) (s : String) :
    Response r r.callback (triple s) := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨_,_,_,rfl,_,_,ok.1.1.2,by trivial,?_,?_⟩
  · simp [Has]
  · intro k ty m
    rw [ok.1.2] at m
    obtain ⟨rfl,rfl⟩ := Prod.mk.inj (List.mem_singleton.mp m)
    exact ⟨.text s,by simp,by trivial⟩

inductive Rewrite (replacement : String) : List Value → List Value → Prop
  | unchanged : Rewrite replacement xs xs
  | changed : Rewrite replacement (triple old) (triple replacement)

theorem result (ok : check r = true) (run : Rewrite replacement (triple old) out) :
    Response r r.output out := by
  have same : r.output = r.callback := by
    simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
    exact ok.2
  rw [same]
  cases run <;> exact lambda ok _
#print axioms result
end CallbackTuple

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List CallbackTuple.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map CallbackTuple.check)).compress
