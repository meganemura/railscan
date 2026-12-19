import VoteSite
open VoteSite VoteReadback VoteDispatch StoryFinder
namespace VoteStages

-- User and reason are recorded at their own argument reads. Later
-- writes do not change the values already passed to the call.
structure InputProof where
  flag : Bool
  callbackAuth : Bool
  throughFinder : Bool
  canFlagRequiresUser : Bool
  untilUserArg : Bool
  keyTest : Bool
  reasonPreserved : Bool
  deriving Lean.FromJson

def auth (p : InputProof) :=
  (p.callbackAuth && p.throughFinder || p.flag && p.canFlagRequiresUser) &&
    p.untilUserArg

def reason (p : InputProof) :=
  !p.flag || p.keyTest && p.reasonPreserved

structure Reads (p : InputProof) (userArg reasonArg : Bool) where
  entered : Bool
  checked : Bool
  validated : Bool
  callback : p.callbackAuth = true → entered = true
  first : p.throughFinder = true → entered = true → checked = true
  guard : p.flag = true → p.canFlagRequiresUser = true → checked = true
  final : p.untilUserArg = true → checked = true → userArg = true
  omitted : p.flag = false → reasonArg = true
  validate : p.keyTest = true → p.flag = true → validated = true
  last : p.reasonPreserved = true → validated = true → reasonArg = true

theorem savedUser (h : Reads p u a) (ok : auth p = true) : u = true := by
  simp only [auth,Bool.and_eq_true,Bool.or_eq_true] at ok
  apply h.final ok.2
  rcases ok.1 with left | right
  · exact h.first left.2 (h.callback left.1)
  · exact h.guard right.1 right.2

theorem savedReason (h : Reads p u a) (ok : reason p = true) : a = true := by
  cases flag : p.flag with
  | false => exact h.omitted flag
  | true =>
    simp [reason,flag] at ok
    exact h.last ok.2 (h.validate ok.1 flag)

def qualify (site : Site) (p : InputProof) :=
  {site with userAtRead := auth p, reasonAtRead := reason p}

-- Earlier receiver reads cannot borrow the proof that a failed call
-- prevented delivery. This predicate is independent of goneMissing.
def beforeGone (site : Site) :=
  site.idScalar || site.kept && site.blocked

theorem receiver (ok : beforeGone site = true)
    (outcome : StoryFinder.Normal ⟨site.idScalar,site.kept,site.blocked⟩ r)
    (tested : r ≠ .missing) : r = .story := by
  have single := (criterion ⟨site.idScalar,site.kept,site.blocked⟩).mp ok _ outcome
  cases r <;> first | rfl | contradiction

example : ∃ c : Site, ready c = true ∧ beforeGone c = false ∧
    StoryFinder.Normal ⟨c.idScalar,c.kept,c.blocked⟩ .many := by
  exact ⟨⟨false,false,false,false,true,true,true,true⟩,rfl,rfl,.bypass rfl rfl⟩

theorem compose {V S : Type} {w : Rules V S} {s t : S} {v : V}
    (h : Reads p u a)
    (finder : StoryFinder.Normal ⟨site.idScalar,site.kept,site.blocked⟩ f)
    (truthy : f ≠ .missing)
    (gone : site.goneMissing = true → f ≠ .many)
    (stable : site.targetStable = true → r = f)
    (sig : selected (qualify site p) rows = some types)
    (exec : u = true → a = true → VoteDispatch.Normal w (bind (args site.isComment r)) s v t) :
    ∃ k, spell k ∈ types ∧ w.has t v k :=
  projection sig (u := u) (a := a) (f := f) (r := r)
    ⟨finder,truthy,gone,stable,savedUser h,savedReason h⟩ exec

#print axioms compose
#print axioms receiver
end VoteStages

open VoteStages
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let (rows,items) ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson?
    (α := List Row × List (Site × InputProof)))
  IO.println (Lean.toJson (items.map fun (s,p) => (beforeGone s,selected (qualify s p) rows))).compress
