import CorrelatedCore
open Body Correlated
namespace Accessor

-- A location is a runtime object identity plus a field, not a method name.
structure Loc where
  objectId : Nat
  field : String
  deriving DecidableEq

abbrev Heap := Loc → V
structure Write where
  loc : Loc
  site : String
  value : V

def update (h : Heap) (e : Write) : Heap :=
  fun l => if l = e.loc then e.value else h l

structure Source where
  id : String
  nullable : Bool
  deriving Lean.FromJson

def bound (xs : List Source) := xs.any (·.nullable)

def Covered (l : Loc) (xs : List Source) (e : Write) :=
  e.loc = l → ∃ src ∈ xs, src.id = e.site ∧ Allowed src.nullable e.value

theorem writer (ok : Covered l xs e) (same : e.loc = l) :
    Allowed (bound xs) e.value := by
  obtain ⟨src,mem,_,val⟩ := ok same
  rcases val with text | ⟨yes,nil⟩
  · exact .inl text
  · exact .inr ⟨List.any_eq_true.mpr ⟨src,mem,yes⟩,nil⟩

theorem history (entry : Allowed true (h l)) (events : List Write)
    (all : ∀ e ∈ events, Covered l xs e) :
    Allowed true ((events.foldl update h) l) := by
  induction events generalizing h with
  | nil => exact entry
  | cons e rest ih =>
    apply ih _ (fun y hy => all y (by simp [hy]))
    unfold update
    split
    · rename_i same
      rcases writer (all e (by simp)) same.symm with t|⟨_,n⟩
      · exact .inl t
      · exact .inr ⟨rfl,n⟩
    · exact entry

-- Rebinding a local doesn't affect a proof about this object. An alias
-- writing the same field does, even when it comes from another local.
theorem retained (events : List Write)
    (away : ∀ w ∈ events, w.loc ≠ l) : (events.foldl update h) l = h l := by
  induction events generalizing h with
  | nil => rfl
  | cons e rest ih =>
    rw [List.foldl_cons,ih (h:=update h e) (fun w hw => away w (by simp [hw]))]
    exact ite_eq_right (Ne.symm (away e (by simp)))

theorem afterWrite (w : Write) (later : List Write) (away : ∀ y ∈ later, y.loc ≠ w.loc) :
    ((w::later).foldl update h) w.loc = w.value := by
  rw [List.foldl_cons,retained later away]
  simp [update]

theorem overwritten (h : Heap) (l : Loc) (s : String) :
    ¬ IsText (([⟨l,"new",.str s⟩,⟨l,"retry",.null⟩] : List Write).foldl update h l) := by
  simp [IsText,update]

#print axioms writer
#print axioms history
#print axioms afterWrite
#print axioms overwritten

structure Pair where
  owner : String
  name : String
  sources : List Source
  deriving Lean.FromJson

def render (p : Pair) :=
  let ty := if bound p.sources then "::String?" else "::String"
  "class " ++ p.owner ++ "\n  def " ++ p.name ++ ": () -> ::String?\n  def " ++
    p.name ++ "=: (" ++ ty ++ ") -> " ++ ty ++ "\nend\n"

-- The oracle is required to read the last stored value and to return the
-- assigned value on a normal setter call. No assumed reader return type.
structure Bridge (world : World) (p : Pair) (l : Loc) (initial : Heap)
    (snapshot : Map → Heap) (getter setter : String) : Prop where
  init : initial l = .null
  trace : ∀ before v after, world.send getter (.obj l.objectId) [] before = some (.ok v,after) → ∃ events : List Write, snapshot before l = events.foldl update initial l ∧
    ∀ e ∈ events, Covered l p.sources e
  get : ∀ before v after, world.send getter (.obj l.objectId) [] before = some (.ok v,after) →
    v = snapshot before l
  put : ∀ before v result after, world.send setter (.obj l.objectId) [v] before = some (.ok result,after) →
    result = v ∧ snapshot after l = v

theorem reader (api : Bridge world p l initial snapshot getter setter)
    (ok : world.send getter (.obj l.objectId) [] before = some (.ok v,after)) :
    Allowed true v := by
  obtain ⟨events,eq,closed⟩ := api.trace before v after ok
  rw [api.get _ _ _ ok,eq]
  exact history (.inr ⟨rfl,api.init⟩) events closed

theorem setterResult (api : Bridge world p l initial snapshot getter setter)
    (input : Allowed (bound p.sources) v)
    (ok : world.send setter (.obj l.objectId) [v] before = some (.ok result,after)) :
    Allowed (bound p.sources) result ∧ snapshot after l = v := by
  obtain ⟨rfl,eq⟩ := api.put _ _ _ _ ok
  exact ⟨input,eq⟩

theorem immediate (api : Bridge world p l initial snapshot getter setter)
    (put : world.send setter (.obj l.objectId) [v] before = some (.ok result,after))
    (get : world.send getter (.obj l.objectId) [] after = some (.ok readValue,last)) :
    readValue = v := (api.get _ _ _ get).trans (api.put _ _ _ _ put).2
#print axioms reader
#print axioms setterResult
#print axioms immediate
end Accessor

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let ps ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Accessor.Pair))
  for p in ps do
    if p.sources.isEmpty then throw (IO.userError "unwitnessed writer")
    IO.print (Accessor.render p)
