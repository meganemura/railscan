import Frontier

namespace Sigfactory.SourceExits

-- Separate conclusion for a new declaration. Preserve every exact
-- singleton obligation, including the actual literal of each body.
def boolMember (name : Bytes) (arg : Bool) : Bytes :=
  fixedHead name arg ++ ascii ['b','o','o','l']

def literalOK (name : Bytes) (arg : Bool) (b : Body) : Bool :=
  match b.origin with
  | .yes => b.valid name arg (fixedHead name arg ++ ascii ['t','r','u','e'])
  | .no => b.valid name arg (fixedHead name arg ++ ascii ['f','a','l','s','e'])
  | .receiver | .argument | .field _ | .noneValue => false

def boolOK (name : Bytes) (arg : Bool) : Frontier → Bool
  | .last b => literalOK name arg b
  | .optionalHit b rest => literalOK name arg b && boolOK name arg rest

theorem literalSelected {arg front chain name}
    (cover : Realizes arg front chain) (ok : boolOK name arg front = true) :
    ∃ b : Body, literalOK name arg b = true ∧ resolve chain = some (arg, b.words) := by
  induction cover with
  | last => exact ⟨_, ok, rfl⟩
  | found => exact ⟨_, (andTrue ok).1, rfl⟩
  | miss _ ih => exact ih (andTrue ok).2

theorem boolSound {arg front chain name member}
    (ok : boolOK name arg front = true) (cover : Realizes arg front chain)
    (decl : member = boolMember name arg) (f : Frame) :
    (∃ v, Send arg f chain v) ∧
    ∀ v, Send arg f chain v → member = boolMember name arg ∧ ∃ t, v = Value.boolean t := by
  obtain ⟨⟨source, origin, label, words⟩, good, hit⟩ := literalSelected cover ok
  cases origin <;> try contradiction
  all_goals
    obtain ⟨exactMember, code⟩ := andTrue good
    obtain ⟨existsValue, _⟩ := dispatchMember exactMember code hit f
    refine ⟨existsValue, fun v h => ⟨decl, ?_⟩⟩
    have run := (sendAgreement arg f chain v).mp h
    have eq := congrArg (fun o : Option (Bool × List Word) => o.bind (fun p => if p.1 = arg then runWords f 7 p.2 [] else none)) hit
    have run := eq.symm.trans run
    have returned := (ite_eq_left (rfl : arg = arg)).symm.trans run
    have src := (labelAgreement code f v).mpr returned
    exact ⟨_, (singleton (of_decide_eq_true exactMember).1 f v).mp src⟩

#print axioms boolSound
end Sigfactory.SourceExits

namespace Sigfactory.SourceExits
private def yesBody : Body :=
  ⟨ascii "def a; true; end".toList, .yes, [], [.push .yes, .leave]⟩
private def noBody : Body :=
  ⟨ascii "def a; false; end".toList, .no, [], [.push .no, .leave]⟩
private def nilBody : Body :=
  ⟨ascii "def a; nil; end".toList, .noneValue, [], [.push .noneValue, .leave]⟩

example : boolOK [97] false (.optionalHit noBody (.optionalHit yesBody (.last noBody))) = true := by
  decide +kernel
example : boolOK [97] false (.optionalHit noBody (.optionalHit nilBody (.last noBody))) = false := by
  decide +kernel
example : boolOK [97] false (.last { noBody with words := yesBody.words }) = false := by
  decide +kernel
end Sigfactory.SourceExits
