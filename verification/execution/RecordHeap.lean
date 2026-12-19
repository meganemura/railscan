import Body

namespace RecordHeap
open Body

-- A single projected text column per identity. Database state is separate
-- from the live receiver, including after a failed update.
structure Row where
  column : Option String
  persisted : Bool
  deriving Lean.ToJson

structure Schema where
  notNull : Bool
  defaultValue : Option String

structure Heap where
  db : Nat → Option (Option String)
  objects : Nat → Row

def fresh (s : Schema) : Row := ⟨s.defaultValue,false⟩
def readColumn (r : Row) : V := (r.column.map V.str).getD .null
def assign (r : Row) (x : Option String) : Row := { r with column := x }
def put (h : Heap) (i : Nat) (r : Row) : Heap :=
  { h with objects := fun j => if j = i then r else h.objects j }

def save (s : Schema) (i : Nat) (h : Heap) : Bool × Heap :=
  let r := h.objects i
  if s.notNull && r.column.isNone then (false,h)
  else (true,{put h i {r with persisted := true} with
    db := fun j => if j = i then some r.column else h.db j})

def find (i : Nat) (h : Heap) : Option Heap := do
  let x ← h.db i
  return put h i ⟨x,true⟩

def Valid (s : Schema) (h : Heap) :=
  ∀ i, s.notNull = true → h.db i ≠ some none

def Synced (h : Heap) (i : Nat) :=
  (h.objects i).persisted = true ∧ h.db i = some (h.objects i).column

theorem unsaved : readColumn (fresh ⟨true,none⟩) = .null := rfl

theorem dirty (x : String) :
    (assign ⟨some x,true⟩ none).persisted = true ∧
    readColumn (assign ⟨some x,true⟩ none) = .null := by exact ⟨rfl,rfl⟩

theorem syncedNonNil {h : Heap} {s i} (db : Valid s h) (nn : s.notNull = true)
    (live : Synced h i) : readColumn (h.objects i) ≠ .null := by
  have no := db i nn
  rw [live.2] at no
  cases hx : (h.objects i).column <;> simp_all [readColumn]

theorem loaded {i h post} (ok : find i h = some post) :
    Synced post i ∧ post.db = h.db := by
  cases hv : h.db i <;> simp [find,hv] at ok
  subst post
  simp [Synced,put,hv]

theorem committed {s i h post} (ok : save s i h = (true,post)) :
    Synced post i ∧ (s.notNull = true → readColumn (post.objects i) ≠ .null) := by
  dsimp only [save] at ok
  split at ok
  · simp at ok
  · rename_i allowed
    simp at ok
    subst post
    cases hx : (h.objects i).column <;> simp_all [Synced,put,readColumn]

theorem failed {s i h post} (bad : save s i h = (false,post)) : post = h := by
  dsimp only [save] at bad
  split at bad <;> simp_all

theorem isolated {s i j h post} (ok : save s i h = (true,post)) (ne : j ≠ i) :
    post.objects j = h.objects j ∧ post.db j = h.db j := by
  dsimp only [save] at ok
  split at ok <;> simp at ok
  subst post
  simp [put,ne]


theorem findNonNil {i h post s} (ok : find i h = some post) (db : Valid s h)
    (nn : s.notNull = true) : readColumn (post.objects i) ≠ .null := by
  obtain ⟨live,same⟩ := loaded ok
  apply syncedNonNil (s := s) _ nn live
  unfold Valid
  rw [same]
  exact db

theorem saveValid {s i h post} (db : Valid s h) (ok : save s i h = (true,post)) :
    Valid s post := by
  intro j nn
  by_cases eq : j = i
  · subst j
    obtain ⟨live,nonNil⟩ := committed ok
    rw [live.2]
    intro bad
    have nil : (post.objects i).column = none := Option.some.inj bad
    exact nonNil nn (by simp [readColumn,nil])
  · rw [(isolated ok eq).2]
    exact db j nn

-- One attested, side-effect-free self reader. No other site is assumed.
def reader (id : Nat) (h : Heap) (site : String) : World :=
  { self := .obj id
    send := fun key recv args fields =>
      let rid := match recv with | .obj i => some i | _ => none
      if key = site ∧ rid = some id ∧ args.isEmpty then
        some (.ok (readColumn (h.objects id)),fields) else none
    permits := fun _ _ => false
    standardError := fun _ => none
    rollback := fun _ => none }

def readerBody (site : String) : Body.Expr :=
  .node "seq" "" [.node "call" site [.node "self" "" []]]

theorem projection (id h site) (st : State) :
    Allows (reader id h site) 4 (readerBody site) st
      (.normal (readColumn (h.objects id))) st := by
  constructor
  · have hit : (reader id h site).send site (.obj id) [] st.heap =
        some (.ok (readColumn (h.objects id)),st.heap) := by
      simp [reader]
    generalize hw : reader id h site = w at *
    have recv : w.self = .obj id := by rw [← hw]; rfl
    have hit' : w.send site w.self [] st.heap =
        some (.ok (readColumn (h.objects id)),st.heap) := by rw [recv,hit]
    have eq : (invoke w site w.self []).run st = (.ok (readColumn (h.objects id)),st) := by
      change (finish (w.send site w.self [] st.heap)).run st = _
      rw [hit']
      rfl
    have lemma1 : (eval w 4 (readerBody site)).run st =
        (.ok (readColumn (h.objects id)),st) := by
      exact eq
    simp [run,lemma1]
  · intro h; cases h

end RecordHeap

#print axioms RecordHeap.unsaved
#print axioms RecordHeap.dirty
#print axioms RecordHeap.syncedNonNil
#print axioms RecordHeap.findNonNil
#print axioms RecordHeap.committed
#print axioms RecordHeap.failed
#print axioms RecordHeap.saveValid
#print axioms RecordHeap.isolated
#print axioms RecordHeap.projection

namespace RecordHeap
open Body

theorem readerValue {id h site st v post}
    (ok : Allows (reader id h site) 4 (readerBody site) st (.normal v) post) :
    v = readColumn (h.objects id) ∧ post = st := by
  have same := ok.1.symm.trans (projection id h site st).1
  simpa using same

theorem loadedReader {i h post s site st v final}
    (ok : find i h = some post) (db : Valid s h) (nn : s.notNull = true)
    (normal : Allows (reader i post site) 4 (readerBody site) st (.normal v) final) :
    v ≠ .null := by
  rw [(readerValue normal).1]
  exact findNonNil ok db nn

theorem savedReader {i h post s site st v final}
    (ok : save s i h = (true,post)) (nn : s.notNull = true)
    (normal : Allows (reader i post site) 4 (readerBody site) st (.normal v) final) :
    v ≠ .null := by
  rw [(readerValue normal).1]
  exact (committed ok).2 nn

theorem dirtyReader (i : Nat) (h : Heap) (site : String) (st : State)
    (saved : (h.objects i).persisted = true) :
    let changed := put h i (assign (h.objects i) none)
    (changed.objects i).persisted = true ∧
      Allows (reader i changed site) 4 (readerBody site) st (.normal .null) st := by
  dsimp
  constructor
  · simp [put,assign,saved]
  · have p := projection i (put h i (assign (h.objects i) none)) site st
    simpa [put,assign,readColumn] using p

end RecordHeap
#print axioms RecordHeap.loadedReader
#print axioms RecordHeap.savedReader
#print axioms RecordHeap.dirtyReader
