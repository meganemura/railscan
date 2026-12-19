namespace ReaderWrites
-- none denotes unknown, some [] denotes no reachable read, nil is a tag.
abbrev Bound := Option (List String)
def covers (b : Bound) (t : String) : Prop :=
  ∀ ts, b = some ts → t ∈ ts

inductive Write where
| must (b : Bound)
| may (b : Bound)

def update (old : Bound) : Write → Bound
| .must b => b
| .may b => do return (← old) ++ (← b)

inductive Step (old : String) : Write → String → Prop
| set {b t} : covers b t → Step old (.must b) t
| aliasHit {b t} : covers b t → Step old (.may b) t
| aliasMiss {b} : Step old (.may b) old

theorem one {a t w u} (prev : covers a t) (h : Step t w u) :
    covers (update a w) u := by
  cases h with
  | set ok => exact ok
  | @aliasHit b z ok =>
    cases a <;> cases b <;> simp_all [covers,update]
  | @aliasMiss b =>
    cases a <;> cases b <;> simp_all [covers,update]

inductive Trace : String → List Write → String → Prop
| done t : Trace t [] t
| next {t u v w ws} : Step t w u → Trace u ws v → Trace t (w::ws) v

theorem sound {t ws v} (h : Trace t ws v) {a} (prev : covers a t) :
    covers (ws.foldl update a) v := by
  induction h generalizing a with
  | done => exact prev
  | next s _ ih => exact ih (one prev s)

def initial : Bound := some ["nil"]
def size : Bound := some ["::Integer"]
example : update initial (.may size) = some ["nil","::Integer"] := rfl
example : update size (.may none) = none := rfl
example : update none (.must size) = size := rfl
example : ¬ covers size "nil" := by simp [covers,size]
end ReaderWrites
#print axioms ReaderWrites.sound
