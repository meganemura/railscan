import ReaderPathCore
open TemplateArgs
namespace RequestSearch

inductive Value where
  | atom (name : String)
  | array (xs : List Value)

def atoms := ["nil","::String","bool","::Integer","::Float","::ActionController::Parameters"]

inductive Input : Value → Prop where
  | atom : t ∈ atoms → Input (.atom t)
  | array : (∀ v ∈ xs, Input v) → Input (.array xs)

def tag : Value → String
  | .atom s => s
  | .array _ => "::Array[::oauth_request_value]"

def tags := atoms ++ ["::Array[::oauth_request_value]"]

theorem projected (h : Input v) : tag v ∈ tags := by
  cases h with
  | atom h => exact List.mem_append_left _ h
  | array => simp [tags,tag]

-- A normal path first uses to_s then scrub, substitution, token quoting
-- and presence. Each contract relates an input tag to a returned tag.
structure Api where
  stringify : Value → String → Prop
  scrub : String → String → Prop
  removeInvalid : String → String → Prop
  quoteTokens : String → String → Prop
  presence : String → String → Prop

def mapsText (r : String → String → Prop) :=
  ∀ x y, x = "::String" → r x y → y = "::String"

structure Valid (a : Api) : Prop where
  first : ∀ v w, Input v → a.stringify v w → w = "::String"
  scrub : mapsText a.scrub
  remove : mapsText a.removeInvalid
  quote : mapsText a.quoteTokens
  presence : ∀ x y, x = "::String" → a.presence x y → y ∈ ["::String","nil"]

inductive Normalize (a : Api) (v : Value) : String → Prop where
  | run : a.stringify v s → a.scrub s t → a.removeInvalid t u →
          a.quoteTokens u w → a.presence w r → Normalize a v r

theorem normalized (ok : Valid a) (input : Input v) (run : Normalize a v r) :
    r ∈ ["::String","nil"] := by
  cases run with
  | run h1 h2 h3 h4 h5 =>
    exact ok.presence _ _ (ok.quote _ _ (ok.remove _ _
      (ok.scrub _ _ (ok.first _ _ input h1) h2) h3) h4) h5

def widen (c : Call) : Call :=
  {c with
    signature := "(::Leaf leaf, ::String? content, ::oauth_request_value query) ?{ (?) -> untyped } -> ::String?"
    formal := [⟨"0",["::Leaf"]⟩,⟨"1",["::String","nil"]⟩,⟨"2",tags⟩]
    actual := [⟨"0",["::Leaf"]⟩,⟨"1",["::String","nil"]⟩,⟨"2",tags⟩]}

theorem delivered (ok : live f (widen c) = true) (input : Input v) :
    ∃ p ∈ (widen c).formal, "2" = p.key ∧ tag v ∈ p.tags :=
  admitted (a := ⟨"2",tags⟩) ok (by simp [widen]) (projected input)

example : ¬ Input (.array [.atom "Upload"]) := by
  intro h
  cases h with
  | array all =>
    cases all _ (List.mem_singleton_self _) with
    | atom h => simp [atoms] at h
#print axioms normalized
#print axioms delivered
end RequestSearch
namespace RequestSearch
abbrev Entry := (String × String) × String

def terms (result : String) :=
  "(::oauth_request_value terms) ?{ (?) -> untyped } -> " ++ result

def contract (name : String) :=
  match name with
  | "matches_for_highlight" => terms "::Array[::String]"
  | "search" => terms "::Leaf::ActiveRecord_Relation"
  | "sanitize_query_syntax" => terms "::String?"
  | _ => "(::Leaf leaf, ::String? content, ::oauth_request_value query) ?{ (?) -> untyped } -> ::String?"

def fixed : List (String × String) :=
  [("::SearchesHelper","highlight_searched_content"),
   ("::Leaf::Searchable","matches_for_highlight"),
   ("::Leaf::_Record","matches_for_highlight")] ++
  ["::Leaf::Searchable::ClassMethods","::Leaf::ActiveRecord_Relation",
   "::Leaf::ActiveRecord_Associations_CollectionProxy"].flatMap fun k =>
   [(k,"search"),(k,"sanitize_query_syntax")]

def required (f : BoundRead.File) : List Entry :=
  (fixed.map fun k => (k,contract k.2)) ++ f.decoded.filterMap fun r =>
    if r.branches == [contract "highlight_searched_content"] then
      match Lean.Json.parse r.key >>= Lean.fromJson? (α := List String) with
      | .ok [owner,"highlight_searched_content",origin] =>
        if owner == origin then some ((owner,"highlight_searched_content"),contract "highlight_searched_content") else none
      | _ => none
    else none

def coherent (f : BoundRead.File) (xs : List Entry) :=
  let rs := required f
  xs.length == 23 && rs.eraseDups.length == 23 && rs.length == 23 &&
    rs.all xs.contains

theorem present (ok : coherent f xs = true) (k : key ∈ fixed) :
    (key,contract key.2) ∈ xs := by
  apply List.contains_iff_mem.mp
  apply (List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2)
  exact List.mem_append_left _ (List.mem_map.mpr ⟨key,k,rfl⟩)
#print axioms present
end RequestSearch
open TemplateReaderPath RequestSearch
def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (System.FilePath.mk (args.drop i).head!)
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := BoundRead.File))
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let b ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := Bundle))
  let old ← IO.ofExcept (Lean.Json.parse (← read 3) >>= Lean.fromJson? (α := BoundRead.File))
  let entries ← IO.ofExcept (Lean.Json.parse (← read 4) >>= Lean.fromJson? (α := List Entry))
  unless coherent f entries && entries.all (fun e => !coherent f (entries.erase e) &&
      !coherent f ((e.1,"stale") :: entries.erase e)) do throw (IO.userError "invalid family")
  let ids := b.checks.map Check.idx
  let qs := [28,29]
  unless ScopeRead.validate old inv && ScopeRead.validate f inv &&
      b.calls.length == 88 && b.calls.map (live f) == b.flags &&
      b.checks.all (accept f b) && ids.eraseDups.length == 8 && ids.contains 30 &&
      (qs ++ ids).eraseDups.length == 10 &&
      (qs ++ ids).all (fun i => b.flags[i]? == some false) && qs.all (fun i =>
        match b.calls[i]? with
        | none => false
        | some c =>
          let before := {c with actual := (widen c).actual}
          c.methodId == 28 && c.idx == 79 && c.hosts == [15,19,20,23] &&
          live f (widen c) && !live old (widen c) && !live old before) do
    throw (IO.userError "query replay failed")
  IO.println (b.flags.count true + ids.length, b.flags.count true + ids.length + qs.length)
