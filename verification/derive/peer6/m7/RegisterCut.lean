import RegisterPath
open DatedDocument CompactJson RegisterPath
namespace RegisterCut

-- Evidence indices in path.json plus response body identity and JSON domain.
def base := [5,6]
def strong := base ++ [0,1,2,3,4]
def weak := base ++ [7]
def available (xs required : List Nat) : Bool := required.all (xs.contains ·)

inductive Claim where
  | array | document | hold
  deriving DecidableEq

def select (xs : List Nat) :=
  if available xs strong then Claim.array
  else if available xs weak then Claim.document else Claim.hold

def Permits (v : Value) : Claim → Prop
  | .array => ∃ xs, compact v = some (.array xs) ∧ xs ≠ [] ∧ xs.length ≤ 10 ∧
      (∀ item ∈ xs, ∃ s, item = .atom (.text s)) ∧ InDomain false (.array xs)
  | .document => ∀ a, compact v = some a → InDomain false a
  | .hold => True

theorem sound {xs x y uri}
    (registered : available xs strong → Created uri x y)
    (json : available xs weak → InDomain false y) :
    Permits y (select xs) := by
  unfold select
  split
  next h => exact rendered (registered h)
  split
  next h => exact optional (json h)
  exact True.intro

theorem withdrawn {xs} (missing : ∃ i ∈ strong, i ∉ xs) :
    select xs ≠ .array := by
  obtain ⟨i,h,absent⟩ := missing
  have no : available xs strong ≠ true := by
    intro ok
    exact absent (by simpa using List.all_eq_true.mp ok i h)
  simp [select,no]; split <;> simp
#print axioms sound
#print axioms withdrawn
-- A returned object need not imply successful validation after rollback.
structure Trace where
  atCheck : Value
  atCommit : Value
  atRender : Value
  uri : String → Bool
  failed : Bool
  rollback : Bool

structure Evidence (xs : List Nat) (t : Trace) : Prop where
  dispatch : 0 ∈ xs → t.failed = true → t.rollback = true
  validation : 1 ∈ xs → rejects t.uri t.atCheck = true → t.failed = true
  transaction : 2 ∈ xs → t.rollback = false
  stable : 3 ∈ xs → t.atCommit = t.atCheck
  receiver : 4 ∈ xs → t.atRender = t.atCommit
  json : 7 ∈ xs → InDomain false t.atRender

theorem compose {xs t} (e : Evidence xs t) :
    Permits t.atRender (select xs) := by
  apply sound (x := t.atCheck) (uri := t.uri)
  · intro ok
    have got : ∀ i ∈ strong, i ∈ xs := by
      intro i hi
      simpa using List.all_eq_true.mp ok i hi
    constructor
    · cases h : rejects t.uri t.atCheck with
      | false => rfl
      | true =>
        have bad := e.dispatch (got 0 (by decide)) (e.validation (got 1 (by decide)) h)
        rw [e.transaction (got 2 (by decide))] at bad
        contradiction
    · exact (e.receiver (got 4 (by decide))).trans (e.stable (got 3 (by decide)))
  · intro ok
    apply e.json
    simpa using List.all_eq_true.mp ok 7 (by decide)
#print axioms compose

-- Other record fields and the dispatch to Hash#compact remain explicit.
theorem transport {xs t} {record : Type} {actual : record}
    {field : record → Option Value} {others : record → Prop}
    (e : Evidence xs t)
    (rest : 5 ∈ xs → others actual)
    (body : 6 ∈ xs → field actual = compact t.atRender)
    (emit : select xs ≠ .hold) :
    others actual ∧ field actual = compact t.atRender ∧ Permits t.atRender (select xs) := by
  have common : ∀ i ∈ base, i ∈ xs := by
    intro i hi
    unfold select at emit
    split at emit
    next hs =>
      have mem : i ∈ strong := List.mem_append_left _ hi
      simpa using List.all_eq_true.mp hs i mem
    split at emit
    next hw =>
      have mem : i ∈ weak := List.mem_append_left _ hi
      simpa using List.all_eq_true.mp hw i mem
    contradiction
  exact ⟨rest (common 5 (by decide)), body (common 6 (by decide)),compose e⟩
#print axioms transport
end RegisterCut

#eval do
  let rows := (List.range 256).map fun mask =>
    let xs := (List.range 8).filter fun i => Nat.testBit mask i
    match RegisterCut.select xs with
    | .array => "array"
    | .document => "document"
    | .hold => "hold"
  IO.println (Lean.toJson rows).compress
