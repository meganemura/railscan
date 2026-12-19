import Lean.Data.Json
namespace NormalTail
-- A finite derivation for normal exits. Exceptions have no constructor
-- except for explicit rescue branches. No termination assumption.
inductive Value
| nil | paths | zero | success | boolean | integer

inductive Fetch : Value → Prop
| success : Fetch .success
| other : Fetch .nil
| rescued : Fetch .nil
| redirect {v} : Fetch v → Fetch v

theorem fetchBound {v} (h : Fetch v) : v = .success ∨ v = .nil := by
  induction h with
  | redirect _ ih => exact ih
  | _ => simp

inductive Rule
| remove | rename | web | exists | assignment
  deriving Lean.FromJson, Lean.ToJson, DecidableEq

inductive Returns : Rule → Value → Prop
| remove : Returns .remove .paths
| rename : Returns .rename .zero
| fetch {v} : Fetch v → Returns .web v
| exists : Returns .exists .boolean
| assignment : Returns .assignment .integer
| early {r} : r ∈ [Rule.remove,.rename,.web] → Returns r .nil

def domain : Rule → List Value
| .remove => [.paths,.nil]
| .rename => [.zero,.nil]
| .web => [.success,.nil]
| .exists => [.boolean]
| .assignment => [.integer]

theorem covers {r v} (h : Returns r v) : v ∈ domain r := by
  cases h with
  | fetch h => rcases fetchBound h with rfl|rfl <;> simp [domain]
  | early h =>
    simp at h
    rcases h with rfl|rfl|rfl <;> simp [domain]
  | _ => simp [domain]

def typeName : Value → String
| .paths => "::Array[::String]"
| .zero => "0"
| .success => "::Net::HTTPSuccess"
| .boolean => "bool"
| .integer => "::Integer"
| .nil => "nil"

def render (r : Rule) :=
  String.intercalate " | " ((domain r).map typeName)

def deps : Rule → List String
| .remove => ["glob","fileutils_force","noop_false"]
| .rename => ["file_rename","image_target"]
| .web => ["sponge","net_http","web_target"]
| .exists => ["pathname","exists"]
| .assignment => ["window_size"]

def rules := [Rule.remove,.rename,.web,.exists,.assignment]
def result (cut : List String) (r : Rule) :=
  if ("normal_paths" :: "dispatch" :: deps r).all (fun d => !cut.contains d)
  then some (render r) else none

theorem emitted {cut r t} (h : result cut r = some t) {v} (run : Returns r v) :
    t = render r ∧ typeName v ∈ (domain r).map typeName ∧ ∀ d ∈ deps r, d ∉ cut := by
  unfold result at h
  split at h
  · rename_i e
    simp at e
    exact ⟨(Option.some.inj h).symm,List.mem_map_of_mem (covers run), e.2.2⟩
  · contradiction
#print axioms fetchBound
#print axioms emitted
end NormalTail
open Lean NormalTail
def main (cut : List String) : IO Unit :=
  IO.println (toJson (rules.map fun r => (r,deps r,result cut r))).compress
