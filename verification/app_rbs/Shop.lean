import Replay
namespace AppRBS.Shop
open Sigfactory.RouteCall

-- The input grammar is a trusted part of a method contract. Only
-- the ordinary result is being established; calls may raise.
structure Head where
  owner : String
  selector : String
  singleton : Bool
  params : String
  deriving DecidableEq

def render (h : Head) (ty : String) :=
  "def " ++ (if h.singleton then "self." else "") ++ h.selector ++ ": " ++ h.params ++ " -> " ++ ty

structure Member where
  owner : String
  text : String
  deriving DecidableEq

def binds (h : Head) (rows : List Member) (ty : String) :=
  rows == [⟨h.owner,render h ty⟩]

def derives (h : Head) (rows : List Member) (start : Kind) (ops : List Op) :=
  binds h rows "::String" && route start ops == some "::String"

theorem result {V : Type} (has : V → Kind → Prop) (fires : V → Op → V → Prop)
    (api : ∀ v op w k r, fires v op w → has v k → next? k op = some r → has w r)
    {x z ops start h rows} (exec : Calls fires x ops z) (init : has x start)
    (ok : derives h rows start ops = true) :
    rows = [⟨h.owner, render h "::String"⟩] ∧ has z .string := by
  simp only [derives,binds,Bool.and_eq_true,beq_iff_eq] at ok
  exact ⟨ok.1,(routeResult has fires api exec init ok.2).2⟩

-- The finder result has to be the required model at every reachable
-- normal exit. Exceptions contribute no postcondition. A wrong receiver
-- on a later operation is not evidence of an exception at the finder.
inductive Exit where
  | raises | model | other | unresolved
  deriving DecidableEq

def fits (xs : List Exit) :=
  xs.contains .model && xs.all (fun e => e == .model || e == .raises)

theorem receiver {xs} (ok : fits xs = true) {e} (mem : e ∈ xs) (normal : e ≠ .raises) :
    e = .model := by
  have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 e mem
  simp [normal] at h
  exact h

def pathOf : Head := ⟨"::ReceiptLink","path_of",true,
  "((::String | ::Integer | ::ActionDispatch::Routing::_PathParameter))"⟩
def path : Head := ⟨"::ReceiptLink","path",false,"() ?{ (?) -> untyped }"⟩
def delivery (name : String) : Head :=
  ⟨"::DeliveryStatus",name,true,"(untyped number) ?{ (?) -> untyped }"⟩

example : fits [.model,.raises] ∧ fits [.raises] = false ∧
    fits [.model,.unresolved] = false ∧ fits [.model,.other] = false := by decide +kernel

#print axioms result
#print axioms receiver
end AppRBS.Shop
