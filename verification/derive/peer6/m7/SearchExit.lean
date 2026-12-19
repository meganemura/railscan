import RelationPath
import Lean
namespace SearchExit
open RelationPath

inductive Model where
  | story | comment | topic
  deriving DecidableEq
inductive Family where
  | plain | proxy | association
  deriving DecidableEq
inductive Result where
  | rel (family : Family) (model : Model)
  | array (model : Model)
  deriving DecidableEq

def paged : Family → Family
  | .proxy => .association
  | f => f

-- These hypotheses describe resolved API calls, not names on arbitrary objects.
structure Contracts {S : Type} (send : Send S Result) : Prop where
  limit : ∀ f m, Edge send "limit" (· = .rel f m) (· = .rel (paged f) m)
  offset : ∀ f m, Edge send "offset" (· = .rel f m) (· = .rel (paged f) m)
  present : Edge send "for_presentation" (· = .rel .plain .topic) (· = .rel .plain .topic)
  collect : ∀ f m, Edge send "to_a" (· = .rel f m) (· = .array m)

theorem ordered {send : Send S Result} (api : Contracts send) (f : Family) (m : Model) :
    Typed send ["limit","offset"] (· = .rel f m) (· = .rel (paged f) m) := by
  cases f <;> exact .step (api.limit _ _) (.step (api.offset _ _) .done)

example : paged .proxy ≠ .proxy := by decide

abbrev tailCalls := ["limit","offset","for_presentation","to_a"]
theorem storyEnd {send : Send S Result} (api : Contracts send)
    (run : Path send tailCalls s (.rel .plain .topic) t v) : v = .array .topic := by
  have typed : Typed send tailCalls (· = .rel .plain .topic) (· = .array .topic) :=
    .step (api.limit _ _) (.step (api.offset _ _) (.step api.present (.step (api.collect _ _) .done)))
  have h := RelationPath.sound typed (x := Result.rel .plain .topic) (y := v) rfl run
  exact h

-- Bang sends discard their result. Re-read the same local after both calls.
structure Bang {S : Type} (send : Send S Result) (localQuery : S → Result) : Prop where
  preserves : ∀ name ∈ ["limit!","offset!"], ∀ s t v,
    localQuery s = .rel .plain .comment → send name s (localQuery s) t v →
    localQuery t = .rel .plain .comment

theorem commentEnd {send : Send S Result} {q : S → Result} (api : Bang send q)
    (before : q s = .rel .plain .comment) (lim : send "limit!" s (q s) t ignored)
    (off : send "offset!" t (q t) u ignored') : q u = .rel .plain .comment :=
  api.preserves _ (by simp) _ _ _ (api.preserves _ (by simp) _ _ _ before lim) off

inductive Method where
  | invalid | comments | stories | perform | results
  deriving DecidableEq

def emptyResults := [Result.rel .plain .story, .rel .plain .comment]
def alternatives : Method → List Result
  | .invalid | .comments => emptyResults
  | .stories | .perform | .results => emptyResults ++ [.array .topic]

inductive Exit {S : Type} (send : Send S Result) (q : S → Result) : Method → Result → Prop where
  | invalid : m = Model.story ∨ m = .comment → Exit send q .invalid (.rel .plain m)
  | reject : k = Method.stories ∨ k = .comments → Exit send q .invalid v → Exit send q k v
  | story : Path send tailCalls s (.rel .plain .topic) t v → Exit send q .stories v
  | comment : q s = .rel .plain .comment → send "limit!" s (q s) t x →
      send "offset!" t (q t) u y → Exit send q .comments (q u)
  | blank : m = Model.story ∨ m = .comment → Exit send q .perform (.rel .plain m)
  | call : k = Method.stories ∨ k = .comments → Exit send q k v → Exit send q .perform v
  | miss : Exit send q .perform v → Exit send q .results v
  | cached : Exit send q .results v → Exit send q .results v
  | rejectedCache : Exit send q .invalid v → Exit send q .results v
  | blankCache : m = Model.story ∨ m = .comment → Exit send q .results (.rel .plain m)

theorem allExits {send : Send S Result} {q : S → Result} (api : Contracts send)
    (bang : Bang send q) (run : Exit send q k v) : v ∈ alternatives k := by
  induction run with
  | invalid h | blank h | blankCache h =>
    rcases h with rfl|rfl <;> simp [alternatives,emptyResults]
  | story path => simp [storyEnd api path,alternatives]
  | comment start lim off => simp [commentEnd bang start lim off,alternatives,emptyResults]
  | reject h _ ih | call h _ ih =>
    rcases h with rfl|rfl <;> simp_all [alternatives]
  | miss _ ih | cached _ ih => exact ih
  | rejectedCache _ ih => exact List.mem_append_left _ ih
#print axioms allExits
end SearchExit

namespace SearchExit
def label : Method → String
  | .invalid => "invalid"
  | .comments => "perform_comment_search!"
  | .stories => "perform_story_search!"
  | .perform => "perform!"
  | .results => "results"

def rbs : Result → String
  | .rel _ _ => "::ActiveRecord::Relation"
  | .array .topic => "::Array[::Topic]"
  | .array .story => "::Array[::Story]"
  | .array .comment => "::Array[::Comment]"

def returns (k : Method) := ((alternatives k).map rbs).eraseDups
structure Scope where
  owner : String
  model : String
  arity : Nat
  actual : List String
  deriving Lean.FromJson

def matchesScope (x : Scope) (name : String) (args : List String) :=
  x.owner == name && x.model == name && x.actual == args && x.arity == x.actual.length

structure Facts where
  story : Scope
  comment : Scope
  exits : List String
  comments : List String
  stories : List String
  reader : String
  methods : List String
  deriving Lean.FromJson

def methods : List Method := [.invalid,.comments,.stories,.perform,.results]
def accept (f : Facts) :=
  matchesScope f.story "Topic" ["@searcher"] &&
  matchesScope f.comment "Comment" [] &&
  f.exits == List.replicate 4 "comment.invalid" ++ List.replicate 4 "story.invalid" ++ ["searched_model.none"] &&
  f.comments == ["limit!","offset!","query"] && f.stories == tailCalls &&
  f.reader == "() -> ::Integer" && f.methods == methods.map label

def emit (f : Facts) (k : Method) :=
  if accept f then some (returns k) else none

theorem permits {send : RelationPath.Send S Result} {q : S → Result} (api : Contracts send)
    (bang : Bang send q) (run : Exit send q k v) (accepted : emit f k = some ts) :
    rbs v ∈ ts := by
  unfold emit at accepted
  split at accepted
  · cases accepted
    simpa [returns] using List.mem_map_of_mem (f := rbs) (allExits api bang run)
  · contradiction
theorem scopeIdentity (ok : emit f k = some ts) :
    f.story.owner = "Topic" ∧ f.story.model = "Topic" ∧ f.story.arity = 1 ∧
    f.comment.owner = "Comment" ∧ f.comment.model = "Comment" ∧ f.comment.arity = 0 := by
  unfold emit at ok
  split at ok
  · next h =>
      simp only [accept,matchesScope,Bool.and_eq_true,beq_iff_eq] at h
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨a,b⟩,c⟩,d⟩,⟨⟨⟨e,g⟩,i⟩,j⟩⟩,_⟩,_⟩,_⟩,_⟩,_⟩ := h
      exact ⟨a,b,by simpa [c] using d,e,g,by simpa [i] using j⟩
  · contradiction
#print axioms scopeIdentity
#print axioms permits
end SearchExit
open SearchExit
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let cases ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "search_exits.json")) >>= Lean.fromJson? (α := List Facts))
  let good :: bad := cases | throw (IO.userError "fixtures")
  unless accept good && bad.length == 8 && !bad.any accept do throw (IO.userError "gate")
  let mut text := "class ::Search\n"
  for k in methods do
    let some ts := emit good k | throw (IO.userError "missing")
    let params := if k == .invalid then "(::String)" else "()"
    text := text ++ "  def " ++ label k ++ ": " ++ params ++ " -> (" ++ String.intercalate " | " ts ++ ")\n"
  IO.FS.writeFile (dir ++ "search.rbs") (text ++ "end\n")

namespace SearchExit
open RelationPath
variable {S : Type} {send : Send S Result} {q : S → Result}

-- Direct calls to a worker need not update the cache. In particular an
-- early invalid call stores a relation even before results is called.
inductive Event (send : Send S Result) (q : S → Result) :
    Option Result → Option Result → Prop where
  | preserve : Event send q old old
  | clear : Event send q old none
  | reject : Exit send q .invalid v → Event send q old (some v)
  | blank : m = Model.story ∨ m = .comment → Event send q old (some (.rel .plain m))
  | fill : Exit send q .perform v → Event send q none (some v)

inductive Trace (send : Send S Result) (q : S → Result) : Nat → Option Result → Prop where
  | fresh : Trace send q 0 none
  | next : Trace send q n old → Event send q old new → Trace send q (n+1) new

theorem cacheOrigin (h : Trace send q n state) : ∀ v, state = some v → Exit send q .results v := by
  induction h with
  | fresh => simp
  | next _ step ih =>
    intro v hv
    cases step with
    | preserve => exact .cached (ih v hv)
    | clear => contradiction
    | reject r => cases hv; exact .rejectedCache r
    | blank h => cases hv; exact .blankCache h
    | fill r => cases hv; exact .miss r

inductive Read (send : Send S Result) (q : S → Result) : Option Result → Result → Prop where
  | hit : Read send q (some v) v
  | miss : Exit send q .perform v → Read send q none v

theorem cachedOutput (api : Contracts send) (bang : Bang send q)
    (past : Trace send q n state) (read : Read send q state v)
    (ok : emit f .results = some ts) : rbs v ∈ ts := by
  apply permits api bang _ ok
  cases read with
  | hit => exact cacheOrigin past _ rfl
  | miss h => exact .miss h

-- An external replacement can smuggle an array of another model.
example : Read send q (some (.array .story)) (.array .story) ∧
    rbs (.array .story) ∉ returns .results := by exact ⟨.hit,by decide⟩

#print axioms cachedOutput
end SearchExit
