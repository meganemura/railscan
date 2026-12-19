import Lean.Data.Json
namespace MailFlow
structure Fact where
  ty : String
  deps : List String
  deriving Lean.FromJson
structure Action where
  calls : List (List Fact)
  exits : List String
  deriving Lean.FromJson

def live (cut deps : List String) := deps.all fun k => !cut.contains k

def accepts (cut : List String) (t : String) (x : Option Fact) :=
  match x with
  | some f => f.ty == t && live cut f.deps
  | none => false

def infer (cut : List String) (a : Action) (i : Nat) : Option String := do
  let row ← a.calls.head?
  let f ← row[i]?
  if live cut ["callers","dispatch","argument_forwarding"] &&
    a.calls.all (fun r => accepts cut f.ty r[i]?) then some f.ty else none

theorem unanimous {a cut i t} (h : infer cut a i = some t) :
    ∀ row ∈ a.calls, ∃ f, row[i]? = some f ∧ f.ty = t ∧ ∀ d ∈ f.deps, d ∉ cut := by
  unfold infer at h
  cases h1 : a.calls.head? with
  | none => simp [h1] at h
  | some r =>
    cases h2 : r[i]? with
    | none => simp [h1,h2] at h
    | some f =>
      simp [h1,h2] at h
      intro row hr
      have ok := h.1.2 row hr
      cases eq : row[i]? with
      | none => simp [accepts,eq] at ok
      | some v =>
        simp [accepts,live,eq] at ok
        exact ⟨v,rfl,ok.1.trans h.2,ok.2⟩

-- The lazy proxy at the class send is never a return of the instance body.
def result (cut : List String) (a : Action) : Option String :=
  if !a.exits.isEmpty && a.exits.all (· == "mail") &&
      live cut ["mail","dispatch","normal_exits"] then some "::Mail::Message" else none

theorem normal {a cut t} (h : result cut a = some t) :
    t = "::Mail::Message" ∧ ∀ e ∈ a.exits, e = "mail" := by
  unfold result at h
  split at h
  · rename_i ok
    simp at ok
    exact ⟨(Option.some.inj h).symm,ok.1.2⟩
  · contradiction

def signature (cut : List String) (a : Action) :=
  ((List.range (a.calls.head?.getD []).length).map (infer cut a)) ++ [result cut a]
#print axioms unanimous
#print axioms normal
end MailFlow
open Lean MailFlow
def main (args : List String) : IO Unit := do
  let file :: cut := args | throw (IO.userError "input")
  let actions ← IO.ofExcept (fromJson? (α := List Action) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (actions.map (signature cut))).compress
