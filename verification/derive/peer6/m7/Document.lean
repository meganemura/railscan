import Lean.Data.Json
namespace Document
open Lean

-- Model the default JSON decoder only. Object keys are strings; absence
-- and an explicit null both produce nil on lookup.
def field (m : Json) (key : String) : Json := (m.getObjVal? key).toOption.getD .null
def Name (x : Json) := x = .null ∨ ∃ s, x = .str s

inductive Fetch (doc : Json) (present : String → Bool) : Json → Json → Prop
  | missing : field doc "client_name" = .null →
      Fetch doc present .null (field doc "redirect_uris")
  | string : field doc "client_name" = .str s →
      Fetch doc present (if present s then .str s else .null) (field doc "redirect_uris")

theorem fields (run : Fetch doc present name redirects) :
    Name name ∧ redirects = field doc "redirect_uris" := by
  cases run with
  | missing => exact ⟨.inl rfl,rfl⟩
  | string =>
    constructor
    · split
      · exact .inr ⟨_,rfl⟩
      · exact .inl rfl
    · rfl

theorem notArray (present : String → Bool) :
    ∃ d, Fetch d present .null (.bool false) := by
  let d := Json.mkObj [("redirect_uris",.bool false)]
  exact ⟨d,by
    have h : field d "client_name" = .null := by rfl
    exact Fetch.missing h⟩

-- Reading a persisted identifier and initializing one are separate cases.
inductive Origin (saved : Json → Prop) : Json → Prop
  | found : saved x → Origin saved x
  | fresh : Origin saved (.str s)

theorem reader (db : ∀ x, saved x → ∃ s, x = Json.str s)
    (origin : Origin saved x) (stored : value = x) : ∃ s, value = Json.str s := by
  subst value
  cases origin with
  | found h => exact db _ h
  | fresh => exact ⟨_,rfl⟩
#print axioms fields
#print axioms notArray
#print axioms reader
end Document
