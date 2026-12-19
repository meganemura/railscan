import Lean.Data.Json
namespace ViewApi

inductive Rule where
  | html | tag | capture | flow | present | provide
  deriving DecidableEq
inductive Value where
  | safe | builder | null | boolean
  deriving DecidableEq

-- Public normal exits. Yielding helpers require no nonlocal block transfer.
inductive Exit : Rule → Value → Prop
  | html : Exit .html .safe
  | named : Exit .tag .safe
  | anonymous : Exit .tag .builder
  | captured : Exit .capture .safe
  | ignored : Exit .capture .null
  | found : Exit .flow .safe
  | written : Exit .flow .null
  | absent : Exit .flow .null
  | present : Exit .present .boolean
  | provided : Exit .provide .null

def types : Rule → List Value
  | .html => [.safe]
  | .tag => [.builder,.safe]
  | .capture | .flow => [.safe,.null]
  | .present => [.boolean]
  | .provide => [.null]

theorem sound {r v} (h : Exit r v) : v ∈ types r := by
  cases h <;> decide

theorem minimal {r v} (m : v ∈ types r) : Exit r v := by
  cases r <;> cases v <;> first | constructor! | contradiction | simp [types] at m

def rbs : Rule → String
  | .html => "::ActiveSupport::SafeBuffer"
  | .tag => "(::ActionView::Helpers::TagHelper::TagBuilder | ::ActiveSupport::SafeBuffer)"
  | .capture | .flow => "::ActiveSupport::SafeBuffer?"
  | .present => "bool"
  | .provide => "nil"

def api : List (String × Rule) :=
  [("raw",.html), ("safe_join",.html), ("to_sentence",.html),
   ("token_list",.html), ("class_names",.html), ("content_tag",.html),
   ("escape_once",.html), ("cdata_section",.html), ("tag",.tag),
   ("capture",.capture), ("content_for",.flow), ("content_for?",.present),
   ("provide",.provide)]

#print axioms sound
#print axioms minimal
def decode : String → List Value
  | "::ActiveSupport::SafeBuffer" => [.safe]
  | "(::ActionView::Helpers::TagHelper::TagBuilder | ::ActiveSupport::SafeBuffer)" => [.builder,.safe]
  | "::ActiveSupport::SafeBuffer?" => [.safe,.null]
  | "bool" => [.boolean]
  | "nil" => [.null]
  | _ => []

theorem reRead {r v text} (h : Exit r v) (eq : text = rbs r) :
    v ∈ decode text := by
  have equal : decode (rbs r) = types r := by cases r <;> rfl
  rw [eq,equal]
  exact sound h
#print axioms reRead
end ViewApi

def main : IO Unit := do
  IO.println (Lean.toJson (ViewApi.api.map fun (name,r) => (name,ViewApi.rbs r))).compress
