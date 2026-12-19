import Lean.Data.Json
namespace SearchTail
inductive Route where
| invalid | comments | stories | perform | cached | tags
deriving Lean.FromJson, Lean.ToJson, DecidableEq

inductive Value where
| relation | topics | tags

-- Invalid queries return searched_model.none, even on the array-valued path.
inductive Normal : Route → Value → Prop
| invalid : Normal .invalid .relation
| comments : Normal .comments .relation
| tag : Normal .tags .tags
| story : Normal .stories .topics
| bad {r v} : r ∈ [Route.comments,.stories,.perform] → Normal .invalid v → Normal r v
| delegate {r v} : r ∈ [Route.comments,.stories] → Normal r v → Normal .perform v
| hit {v} : Normal .perform v → Normal .cached v
| miss {v} : Normal .invalid v → Normal .cached v

def name : Value → String
| .relation => "::ActiveRecord::Relation"
| .topics => "::Array[::Topic]"
| .tags => "::Array[::Tag]"

def types : Route → List String
| .invalid | .comments => [name .relation]
| .tags => [name .tags]
| _ => [name .relation,name .topics]

theorem sound {r v} (h : Normal r v) : name v ∈ types r := by
  induction h with
  | bad m _ ih => simp at m; rcases m with rfl|rfl|rfl <;> simp_all [types]
  | delegate m _ ih => simp at m; rcases m with rfl|rfl <;> simp_all [types]
  | _ => simp_all [types]

def base := ["none","searched_model"]
def comments := base ++ ["comment_scope"]
def stories := base ++ ["topic_scope","relation_merge","to_a"]
def both := comments ++ stories

def deps : Route → List String
| .invalid => base
| .comments => comments
| .stories => stories
| .perform => both
| .cached => both ++ ["memo_writes"]
| .tags => ["tag_scope","yield_tag","map"]

def plans := [Route.invalid,.comments,.stories,.perform,.cached,.tags]
def emit (r : Route) (cut : List String) :=
  if ("dispatch" :: deps r).all (fun d => !cut.contains d) then some (types r) else none

theorem covered {r cut ts v} (ok : emit r cut = some ts) (h : Normal r v) :
    name v ∈ ts ∧ ∀ d ∈ deps r, d ∉ cut := by
  unfold emit at ok
  split at ok
  · rename_i avail
    simp at avail
    cases ok
    exact ⟨sound h,avail.2⟩
  · contradiction
#print axioms covered
end SearchTail
open Lean SearchTail
def main (cut : List String) : IO Unit :=
  IO.println (toJson (plans.map fun r => (r,deps r,emit r cut))).compress
