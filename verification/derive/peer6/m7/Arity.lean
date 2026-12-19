import Lean.Data.Json
namespace Arity
structure Frame (V : Type) where
  positional : List V
  keywords : List (String × V)
  block : Bool

def rest (bottom : V → Prop) (f : Frame V) :=
  (∀ x ∈ f.positional, bottom x) ∧ (∀ kv ∈ f.keywords, bottom kv.2)

def empty (f : Frame V) := f.positional = [] ∧ f.keywords = []

theorem equivalent {bottom : V → Prop} (strict : ∀ x, ¬ bottom x) (f : Frame V) :
    rest bottom f ↔ empty f := by
  constructor
  · intro h
    constructor
    · cases e : f.positional with
      | nil => rfl
      | cons x xs => exact False.elim (strict x (h.1 x (by simp [e])))
    · cases e : f.keywords with
      | nil => rfl
      | cons x xs => exact False.elim (strict x.2 (h.2 x (by simp [e])))
  · rintro ⟨p,k⟩
    simp [rest,p,k]

def kwOnly (bottom : V → Prop) (f : Frame V) :=
  f.positional = [] ∧ (∀ kv ∈ f.keywords, bottom kv.2)

theorem kwEquivalent {bottom : V → Prop} (strict : ∀ x, ¬ bottom x) (f : Frame V) :
    rest bottom f ↔ kwOnly bottom f := by
  constructor
  · intro h
    exact ⟨((equivalent strict f).mp h).1,h.2⟩
  · rintro ⟨e,h⟩
    exact ⟨by simp [e],h⟩

theorem preserve {bottom : V → Prop} (strict : ∀ x, ¬ bottom x)
    (run : Frame V → S → R → S → Prop) (post : R → Prop) :
    (∀ f, rest bottom f → ∀ s r t, run f s r t → post r) ↔
    (∀ f, empty f → ∀ s r t, run f s r t → post r) := by
  simp only [equivalent strict]

-- A static compatibility test can admit an unknown argument at bot.
example : ∃ f : Frame (Option Nat), rest (fun x => x = none) f ∧ ¬ empty f := by
  exact ⟨⟨[none],[],false⟩,by simp [rest,empty]⟩
#print axioms preserve
end Arity
namespace Arity
structure Delta where
  owner : String
  name : String
  before : String
  after : String
  deriving Lean.FromJson

abbrev Signature := String × String × List String
abbrev Effective := (String × String) × Signature × Signature

def matchesDelta (shape : String) (e : Effective) (d : Delta) :=
  e.1.2 == d.name && e.2.1 == (d.owner,"public",[d.before]) &&
  e.2.2 == (d.owner,"public",[d.after]) &&
  d.before.startsWith "(*bot, **bot) ?{ (?) -> untyped } -> " &&
  d.after == shape ++ (d.before.drop "(*bot, **bot)".length).toString

def covers (shape : String) (ds : List Delta) (es : List Effective) :=
  (es.map Prod.fst).eraseDups.length == es.length &&
  es.all (fun e => ds.any (matchesDelta shape e)) &&
  ds.all (fun d => es.any fun e => e.1.1 == d.owner && matchesDelta shape e d)
end Arity
open Arity

def main (args : List String) : IO Unit := do
  let ds ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Delta))
  let es ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Effective))
  let shape := if args[2]? == some "kw" then "(**bot)" else "()"
  unless ds.length == 219 && es.length == 224 && covers shape ds es do throw (IO.userError "coverage")
  for e in es do
    let bad := (e.1,e.2.1,e.2.1)
    if ds.any (matchesDelta shape bad) then throw (IO.userError "stale")
  IO.println (ds.length, es.length)
