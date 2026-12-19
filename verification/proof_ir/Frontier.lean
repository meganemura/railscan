import Lookup

namespace Sigfactory.SourceExits

-- A possible override may be absent, but cannot mean arbitrary code.
-- A required final hit prevents empty sets from proving a contract.
structure Body where
  source : Bytes
  origin : Origin
  label : Bytes
  words : List Word

inductive Frontier where
  | last (b : Body)
  | optionalHit (b : Body) (rest : Frontier)

def Body.valid (name : Bytes) (arg : Bool) (member : Bytes) (b : Body) : Bool :=
  acceptsMember name arg b.source b.origin member &&
    matchesWords name arg b.source b.label b.words

def valid (name : Bytes) (arg : Bool) (member : Bytes) : Frontier → Bool
  | .last b => b.valid name arg member
  | .optionalHit b rest => b.valid name arg member && valid name arg member rest

-- Each possible first hit has an unconstrained suffix.
inductive Realizes (arg : Bool) : Frontier → List Slot → Prop where
  | last : Realizes arg (.last b) (.hit arg b.words :: tail)
  | found : Realizes arg (.optionalHit b rest) (.hit arg b.words :: tail)
  | miss : Realizes arg rest tail → Realizes arg (.optionalHit b rest) (.absent :: tail)

theorem inhabited (arg : Bool) (front : Frontier) : ∃ chain, Realizes arg front chain := by
  cases front with
  | last b => exact ⟨[.hit arg b.words], .last⟩
  | optionalHit b rest => exact ⟨[.hit arg b.words], .found⟩

theorem andTrue {x y : Bool} (h : (x && y) = true) : x = true ∧ y = true := by
  cases x <;> cases y <;> first | cases h; exact ⟨rfl, rfl⟩ | contradiction

theorem selected {arg front chain name member}
    (cover : Realizes arg front chain) (ok : valid name arg member front = true) :
    ∃ b : Body, b.valid name arg member = true ∧ resolve chain = some (arg, b.words) := by
  induction cover with
  | last => exact ⟨_, ok, rfl⟩
  | found => exact ⟨_, (andTrue ok).1, rfl⟩
  | miss _ ih => exact ih (andTrue ok).2

theorem frontierMember {arg front chain name member}
    (ok : valid name arg member front = true) (cover : Realizes arg front chain) (f : Frame) :
    (∃ v, Send arg f chain v) ∧ ∀ v, Send arg f chain v → Satisfies name f arg member v := by
  obtain ⟨b, hb, hr⟩ := selected cover ok
  obtain ⟨source, words⟩ := andTrue hb
  exact dispatchMember source words hr f

#print axioms inhabited
#print axioms frontierMember
end Sigfactory.SourceExits

namespace Sigfactory.SourceExits
private def identityBody (text : String) : Body :=
  ⟨ascii text.toList, .argument, [], [.push .argument, .leave]⟩

private def fallback : Frontier := .last (identityBody "def f(x)\n  x\nend")
private def changed : Body := identityBody "def f(y)\n  y\nend"
private def bad : Body :=
  ⟨ascii "def f(x)\n  nil\nend".toList, .noneValue, [], [.push .noneValue, .leave]⟩

private def checkProjection := valid [102] true (projection [102])

example : checkProjection (.optionalHit changed fallback) = true := by decide +kernel
example : checkProjection (.optionalHit bad fallback) = false := by decide +kernel
example : checkProjection (.optionalHit changed (.last bad)) = false := by decide +kernel
example : checkProjection (.optionalHit { changed with words := bad.words } fallback) = false := by
  decide +kernel
end Sigfactory.SourceExits
