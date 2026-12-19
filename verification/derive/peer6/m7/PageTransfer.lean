import ArrayChoice
namespace PageTransfer

inductive Edge where
  | limit | offset | present | hydrate

inductive Stage where
  | scope | limited | ready | shown | hydrated

def advance : Edge → Stage × Stage
  | .limit => (.scope,.limited)
  | .offset => (.limited,.ready)
  | .present => (.ready,.shown)
  | .hydrate => (.shown,.hydrated)

-- States include the current receiver. Edge calls include argument
-- evaluation. Materialization returns the elements seen at first.
structure Contracts (S V : Type) where
  has : Stage → S → Prop
  element : V → Prop
  call : Edge → S → S → Prop
  load : S → List V → Prop
  edge : ∀ e s t, has (advance e).1 s → call e s t → has (advance e).2 t
  array : ∀ s xs, has .hydrated s → load s xs → ∀ x ∈ xs, element x

variable {S V : Type}

theorem chain {xs ys zs writes : List V} (w : Contracts S V)
    (input : w.has .scope a)
    (limit : w.call .limit a b) (offset : w.call .offset b c)
    (present : w.call .present c d) (hydrate : w.call .hydrate d e)
    (load : w.load e xs) (select : ArrayChoice.Normal xs .many (.array ys))
    (origin : ∀ x ∈ zs, x ∈ ys ∨ x ∈ writes)
    (safe : ∀ x ∈ writes, w.element x) :
    ∀ x ∈ zs, w.element x := by
  have limited := w.edge .limit _ _ input limit
  have ready := w.edge .offset _ _ limited offset
  have shown := w.edge .present _ _ ready present
  have hydrated := w.edge .hydrate _ _ shown hydrate
  exact ArrayChoice.afterWrites w.element (w.array e xs hydrated load) select origin safe

#print axioms chain
end PageTransfer

namespace PageTransfer

def expected (model : String) :=
  let p := "::_" ++ model ++ "Page"
  let arg := if model == "Story" then "" else "::User?"
  ["(::Integer) -> " ++ p ++ "Limited",
   "(::Integer) -> " ++ p ++ "Offset",
   "(" ++ arg ++ ") -> " ++ p ++ "Presented",
   "(::User?) -> " ++ p ++ "Hydrated",
   "() -> ::Array[::" ++ model ++ "]",
   "(" ++ p ++ "Scope) -> [ ::Array[::" ++ model ++ "], bool ]"]

def matchesPage (model : String) (rows : List String) :=
  ["Story","Topic"].contains model && rows == expected model

theorem linked {S V : Type} {a b c d e : S} {model : String} {rows : List String} {xs ys zs writes : List V} (w : Contracts S V)
    (admit : String → V → Prop)
    (checked : matchesPage model rows = true)
    (bind : ∀ x, w.element x → admit model x)
    (input : w.has .scope a)
    (limit : w.call .limit a b) (offset : w.call .offset b c)
    (present : w.call .present c d) (hydrate : w.call .hydrate d e)
    (load : w.load e xs) (select : ArrayChoice.Normal xs .many (.array ys))
    (origin : ∀ x ∈ zs, x ∈ ys ∨ x ∈ writes)
    (safe : ∀ x ∈ writes, w.element x) :
    rows = expected model ∧ ∀ x ∈ zs, admit model x := by
  refine ⟨eq_of_beq (Bool.and_eq_true _ _ |>.mp checked).2, ?_⟩
  exact fun x m => bind x (chain w input limit offset present hydrate load select origin safe x m)

#print axioms linked
end PageTransfer

def main (args : List String) : IO Unit := do
  unless args.length == 12 do throw (IO.userError "arity")
  for model in ["Story","Topic"] do
    let rows := (if model == "Story" then args else args.drop 6).take 6
    unless PageTransfer.matchesPage model rows do throw (IO.userError model)
    for i in List.range 6 do
      if PageTransfer.matchesPage model (rows.set i "untyped") then throw (IO.userError "edit")
