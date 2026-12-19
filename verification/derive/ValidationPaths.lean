import Lean.Data.Json
namespace ValidationPaths
-- Normal leaves after guards and exception handling in the pinned methods.
inductive Path where
| silent | add | regex | mail | note | text | rendered | recipient
deriving DecidableEq
open Path

-- Record the receiver-independent distinction between setter invocation
-- and the same invocation in assignment syntax.
def result : Path → String
| silent => "nil"
| add => "::ActiveModel::Error"
| regex => "::Regexp"
| mail => "::ModMail"
| note => "::ModNote"
| text | rendered | recipient => "::String"

def plans : List (Nat × List Path) :=
  [(574,[silent,add]),(579,[silent,add]),
   (585,[regex]),(580,[silent,regex,add]),
   (873,[silent,mail]),(876,[silent,mail,note]),
   (718,[text,silent,add]),(735,[text,silent,add]),
   (107,[silent,recipient,rendered])]

inductive Outcome where
| ok (p : Path) | invalidRegexp | otherException

def rescueSelector : Outcome → Option Path
| .ok p => some p
| .invalidRegexp => some add
| .otherException => none

theorem selector {o p} (ordinary : ∀ x, o = .ok x → x = silent ∨ x = regex)
    (h : rescueSelector o = some p) : p ∈ [silent,regex,add] := by
  cases o with
  | ok x =>
    obtain rfl : x = p := Option.some.inj h
    rcases ordinary x rfl with rfl | rfl <;> simp
  | invalidRegexp => cases h; simp
  | otherException => contradiction

def unionT (ps : List Path) := (ps.map result).eraseDups
theorem included {V : Type} {fits : V → String → Prop} {v : V} {ps p}
    (h : p ∈ (ps : List Path)) (contract : fits v (result p)) :
    ∃ t ∈ unionT ps, fits v t :=
  ⟨_,by simpa [unionT] using (List.mem_map_of_mem (f := result) h),contract⟩
end ValidationPaths
#print axioms ValidationPaths.selector
#print axioms ValidationPaths.included
open ValidationPaths
def main : IO Unit :=
  IO.println (Lean.toJson (plans.map fun (i,ps) => (i,unionT ps))).compress
