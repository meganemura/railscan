import SourceExits

namespace Sigfactory.SourceExits

-- Exactly one ASCII instance member. No overloads, annotations or aliases.
def memberHead (name : Bytes) : Bytes :=
  ascii ['d','e','f',' '] ++ name ++ ascii [':',' ']

def fixedHead (name : Bytes) (arg : Bool) : Bytes :=
  memberHead name ++ (if arg then ascii ['(','t','o','p',')'] else ascii ['(',')']) ++
    ascii [' ','-','>',' ']

def projection (name : Bytes) : Bytes :=
  memberHead name ++ ascii ['[','T',']',' ','(','T',')',' ','-','>',' ','T']

-- A relation on literal declaration bytes and a value returned from a call.
-- For self we establish receiver identity, a sufficient condition. For
-- polymorphism every predicate on values is a possible instantiation.
inductive Satisfies (name : Bytes) (f : Frame) : Bool → Bytes → Value → Prop where
  | selfRet : Satisfies name f arg (fixedHead name arg ++ ascii ['s','e','l','f']) f.receiver
  | trueRet : Satisfies name f arg (fixedHead name arg ++ ascii ['t','r','u','e']) (.boolean true)
  | falseRet : Satisfies name f arg (fixedHead name arg ++ ascii ['f','a','l','s','e']) (.boolean false)
  | nilRet : Satisfies name f arg (fixedHead name arg ++ ascii ['n','i','l']) .nilValue
  | param : (∀ T : Value → Prop, T f.argument → T v) →
      Satisfies name f true (projection name) v

def candidate (name : Bytes) (arg : Bool) : Origin → Option Bytes
  | .argument => if arg then some (projection name) else none
  | .receiver => some (fixedHead name arg ++ ascii ['s','e','l','f'])
  | .yes => some (fixedHead name arg ++ ascii ['t','r','u','e'])
  | .no => some (fixedHead name arg ++ ascii ['f','a','l','s','e'])
  | .noneValue => some (fixedHead name arg ++ ascii ['n','i','l'])
  | .field _ => none

def acceptsMember (name : Bytes) (arg : Bool) (source : Bytes) (origin : Origin)
    (member : Bytes) : Bool :=
  decide (check name arg source [origin] = true ∧ candidate name arg origin = some member)

theorem memberSound {name arg source origin member}
    (ok : acceptsMember name arg source origin member = true) (f : Frame) :
    (∃ v, Executes name arg source f v) ∧
    ∀ v, Executes name arg source f v → Satisfies name f arg member v := by
  unfold acceptsMember at ok
  obtain ⟨body, signature⟩ := of_decide_eq_true ok
  refine ⟨(sound body f).1, ?_⟩
  intro v run
  rw [(singleton body f v).mp run]
  cases origin with
  | field => contradiction
  | argument =>
    cases arg with
    | false => contradiction
    | true => cases signature; exact .param (fun _ h => h)
  | receiver => cases signature; exact .selfRet
  | yes => cases signature; exact .trueRet
  | no => cases signature; exact .falseRet
  | noneValue => cases signature; exact .nilRet

theorem machineMember {name arg source origin member label words}
    (ok : acceptsMember name arg source origin member = true)
    (code : matchesWords name arg source label words = true)
    (f : Frame) (v : Value) (returned : runWords f 7 words [] = some v) :
    Satisfies name f arg member v :=
  (memberSound ok f).2 v ((labelAgreement code f v).mpr returned)

end Sigfactory.SourceExits
