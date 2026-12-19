import VoteReadback
import FinderRoute
open VoteDispatch VoteReadback StoryFinder
namespace VoteSite

-- Result.story denotes a single record of the selected model.
def args (comment : Bool) (a : Result) : Args :=
  if comment then ⟨none,some (a == .story),none⟩
  else ⟨none,none,some (a == .story)⟩

structure Site where
  isComment : Bool
  idScalar : Bool
  kept : Bool
  blocked : Bool
  goneMissing : Bool
  targetStable : Bool
  userAtRead : Bool
  reasonAtRead : Bool
  deriving Lean.FromJson

def ready (c : Site) :=
  (c.idScalar || c.kept && c.blocked || c.goneMissing) &&
    c.targetStable && c.userAtRead && c.reasonAtRead

structure Delivery (c : Site) (found received : Result) (user reason : Bool) : Prop where
  finder : StoryFinder.Normal (Evidence.mk c.idScalar c.kept c.blocked) found
  truthy : found ≠ .missing
  gone : c.goneMissing = true → found ≠ .many
  kept : c.targetStable = true → received = found
  auth : c.userAtRead = true → user = true
  reasonOk : c.reasonAtRead = true → reason = true

theorem inputs (valid : ready c = true) (call : Delivery c f r u a) :
    r = .story ∧ u = true ∧ a = true := by
  simp only [ready,Bool.and_eq_true,Bool.or_eq_true] at valid
  obtain ⟨⟨⟨guard,target⟩,auth⟩,reason⟩ := valid
  refine ⟨?_,call.auth auth,call.reasonOk reason⟩
  have single : f ≠ .many := by
    rcases guard with h|h
    · apply (criterion _).mp _ _ call.finder
      simpa only [eligible,Bool.or_eq_true,Bool.and_eq_true] using h
    · exact call.gone h
  rw [call.kept target]
  have notNil := call.truthy
  cases f <;> first | rfl | contradiction

end VoteSite

namespace VoteSite
theorem resultAtSite {V S : Type} {w : Rules V S} {s t : S} {v : V}
    (valid : ready c = true) (call : Delivery c f r u a)
    (checked : check rows = true) (member : row ∈ rows)
    (applicable : applies row (args c.isComment .story))
    (exec : u = true → a = true → VoteDispatch.Normal w (bind (args c.isComment r)) s v t) :
    ∃ k, spell k ∈ row.result ∧ w.has t v k := by
  obtain ⟨eq,user,reason⟩ := inputs valid call
  subst r
  exact everyApplicable checked member applicable (exec user reason)

def selected (c : Site) (rows : List Row) : Option (List String) :=
  if ready c && check rows then
    let a := args c.isComment .story
    (rows.find? fun r => r.enabled.contains a.enabled &&
      r.comment.contains a.comment && r.story.contains a.story).map Row.result
  else none

#print axioms inputs
#print axioms resultAtSite
end VoteSite

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let (rows,sites) ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson?
    (α := List Row × List VoteSite.Site))
  IO.println (Lean.toJson (sites.map fun s => VoteSite.selected s rows)).compress

namespace VoteSite
theorem projection {V S : Type} {w : Rules V S} {s t : S} {v : V}
    (ok : selected c rows = some types) (call : Delivery c f r u a)
    (exec : u = true → a = true → VoteDispatch.Normal w (bind (args c.isComment r)) s v t) :
    ∃ k, spell k ∈ types ∧ w.has t v k := by
  unfold selected at ok
  split at ok
  · rename_i h
    obtain ⟨valid,checked⟩ := Bool.and_eq_true _ _ |>.mp h
    obtain ⟨row,found,rfl⟩ := Option.map_eq_some_iff.mp ok
    have hits := List.find?_some found
    apply resultAtSite valid call checked (List.mem_of_find?_eq_some found) _ exec
    simp only [Bool.and_eq_true,List.contains_iff_mem] at hits
    exact ⟨hits.1.1,hits.1.2,hits.2⟩
  · contradiction
#print axioms projection
end VoteSite
