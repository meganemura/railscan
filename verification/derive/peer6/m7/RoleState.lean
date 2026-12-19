namespace RoleState
structure State where
  discriminator : Option String
  target : Option String
  foreignId : Option Int

def Closed (types : List String) (s : State) :=
  (∀ c, s.discriminator = some c → c ∈ types) ∧
  (∀ c, s.target = some c → c ∈ types)

def Aligned (s : State) := ∀ c, s.target = some c → s.discriminator = some c

def reader (name : String) (s : State) :=
  if s.discriminator == some name then s.target else none

theorem narrow {s name actual} (ok : Aligned s) (read : reader name s = some actual) :
    actual = name := by
  unfold reader at read
  split at read
  next eq =>
    have h := ok _ read
    rw [h] at eq
    simpa using eq
  contradiction

example : let s : State := ⟨some "Page",some "Picture",none⟩
          reader "Page" s = some "Picture" := by decide
end RoleState

namespace RoleState
def Member (types : List String) (name : Option String) :=
  ∀ c, name = some c → c ∈ types

def Good (types : List String) (s : State) := Closed types s ∧ Aligned s

inductive Step (types : List String) : State → State → Prop
  | assign (s t id) : Member types t → Step types s ⟨t,t,id⟩
  | reload (s t) : (∀ c, t = some c → s.discriminator = some c) →
      Step types s {s with target := t}
  | replaceType (s t) : Member types t → Step types s ⟨t,none,s.foreignId⟩
  | replaceId (s id) : Step types s {s with foreignId := id, target := none}

theorem preserve {types s t} (ok : Good types s) (step : Step types s t) : Good types t := by
  cases step with
  | assign _ _ mem => exact ⟨⟨mem,mem⟩,fun _ h => h⟩
  | reload _ link => exact ⟨⟨ok.1.1,fun c eq => ok.1.1 c (link c eq)⟩,link⟩
  | replaceType _ mem => exact ⟨⟨mem,by simp⟩,by simp [Aligned]⟩
  | replaceId _ => exact ⟨⟨ok.1.1,by simp⟩,by simp [Aligned]⟩

inductive Trace (types : List String) : State → State → Prop
  | stop s : Trace types s s
  | next {s t u} : Trace types s t → Step types t u → Trace types s u

theorem after {types s t} (h : Good types s) (tr : Trace types s t) :
    Good types t := by
  induction tr with
  | stop => exact h
  | next _ step ih => exact preserve ih step

theorem projected {types s t} (h : Good types s) (tr : Trace types s t) :
    Member types t.discriminator ∧ Member types t.target ∧
    ∀ name c, reader name t = some c → c = name := by
  have ht := after h tr
  exact ⟨ht.1.1,ht.1.2,fun _ _ => narrow ht.2⟩

-- The conditional id method checks the discriminator only. It never
-- dereferences the target, even when the association cache is stale.
def conditionalId (name : String) (s : State) : Option Int :=
  if s.discriminator == some name then s.foreignId else none

theorem returnedId {s name n} (normal : conditionalId name s = some n) :
    s.discriminator = some name ∧ s.foreignId = some n := by
  unfold conditionalId at normal
  split at normal
  next eq => exact ⟨by simpa using eq,normal⟩
  contradiction

example : conditionalId "Page" ⟨some "Page",none,some 3⟩ = some 3 := rfl
#print axioms projected
#print axioms returnedId
end RoleState
