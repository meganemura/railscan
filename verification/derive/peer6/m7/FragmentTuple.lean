import Lean.Data.Json
namespace FragmentTuple
inductive Atom where
  | book | leaf | relation | flag | text | missing
  deriving DecidableEq
inductive Field where
  | one (a : Atom)
  | optional (a : Atom)

def Fits (a : Atom) : Field → Prop
  | .one b => a = b
  | .optional b => a = .missing ∨ a = b

inductive Typed : List Atom → List Field → Prop
  | nil : Typed [] []
  | cons : Fits a f → Typed xs fs → Typed (a::xs) (f::fs)

inductive Part where
  | views | atom (a : Atom) | nested (xs : List Atom)
  deriving DecidableEq

-- A digest wraps the original array. flatten!(1) opens only the wrapper.
def tail (digest : Bool) (xs : List Atom) : List Part :=
  if digest then [.atom .text,.nested xs] else xs.map .atom

def key (env digest : Bool) (xs : List Atom) :=
  ([Part.views, .atom (if env then .text else .missing)] ++ tail digest xs).filter
    (· != .atom .missing)

inductive Allowed (fs : List Field) : Part → Prop
  | header : Allowed fs .views
  | string : Allowed fs (.atom .text)
  | flat : f ∈ fs → Fits a f → a ≠ .missing → Allowed fs (.atom a)
  | nested : Typed xs fs → Allowed fs (.nested xs)

theorem element {xs fs} (valid : Typed xs fs) (ha : a ∈ xs) :
    ∃ f ∈ fs, Fits a f := by
  induction valid with
  | nil => contradiction
  | cons h _ ih =>
    rcases List.mem_cons.mp ha with eq | mem
    · subst a; exact ⟨_,List.mem_cons_self ..,h⟩
    · obtain ⟨f,hf,fit⟩ := ih mem
      exact ⟨f,List.mem_cons_of_mem _ hf,fit⟩

theorem normal {xs fs env digest v} (valid : Typed xs fs)
    (read : v ∈ key env digest xs) : Allowed fs v := by
  obtain ⟨h,keep⟩ := List.mem_filter.mp read
  simp at keep
  rcases List.mem_append.mp h with h | h
  · simp only [List.mem_cons,List.not_mem_nil,or_false] at h
    rcases h with rfl | rfl
    · exact .header
    · cases env
      · contradiction
      · exact .string
  · cases digest with
    | true =>
      simp [tail] at h
      rcases h with rfl | rfl
      · exact .string
      · exact .nested valid
    | false =>
      obtain ⟨a,ha,rfl⟩ := List.mem_map.mp h
      obtain ⟨f,mem,fit⟩ := element valid ha
      exact .flat mem fit (by simpa using keep)

example : Part.nested [.missing] ∈ key false true [.missing] := by decide
example : Part.atom .missing ∉ key true false [.missing] := by decide
#print axioms normal

def scalarKey (env digest : Bool) (x : Atom) :=
  key env false (if digest then [.text,x] else [x])

theorem scalar {env digest v} (read : v ∈ scalarKey env digest .book) :
    v = .views ∨ v = .atom .text ∨ v = .atom .book := by
  cases env <;> cases digest <;> simp [scalarKey,key,tail] at read <;> grind

def atom : Atom → String
  | .book => "::Book"
  | .leaf => "::Leaf"
  | .relation => "::Book::ActiveRecord_Relation"
  | .flag => "bool"
  | .text => "::String"
  | .missing => "nil"

def flat : Field → String
  | .one x | .optional x => atom x

def child : Field → String
  | .one x => atom x
  | .optional x => atom x ++ "?"

def render (fs : List Field) :=
  let nested := "[ " ++ String.intercalate ", " (fs.map child) ++ " ]"
  "::Array[" ++ String.intercalate " | "
    ([":views","::String"] ++ fs.map flat ++ [nested]).eraseDups ++ "]"

def examples : List (List Field) :=
  [[.one .relation,.one .flag],
   [.one .book,.optional .flag,.one .text],
   [.one .leaf,.one .book,.optional .flag,.one .text]]
#print axioms scalar
end FragmentTuple

def main : IO Unit := do
  let arrays := FragmentTuple.examples.map FragmentTuple.render
  IO.println (Lean.toJson ("::Array[:views | ::String | ::Book]" :: arrays)).compress
