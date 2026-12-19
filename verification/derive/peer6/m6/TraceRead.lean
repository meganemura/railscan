import BoundRead
open Body RecordHeap
namespace TraceRead

-- A certificate tracks a receiver identity, not a variable name.
inductive Event where
  | write (target : Nat) (value : Option String)
  | attemptSave
  | reload

def update (i : Nat) (known : Bool) : Event → Bool
  | .write j v => if i = j then v.isSome else known
  | .attemptSave => known
  | .reload => true

inductive Steps (s : Schema) (i : Nat) : Heap → List Event → Heap → Prop where
  | done : Steps s i h [] h
  | write : Steps s i (put h j (assign (h.objects j) v)) es out →
      Steps s i h (.write j v :: es) out
  | save : RecordHeap.save s i h = (ok,next) → Steps s i next es out →
      Steps s i h (.attemptSave :: es) out
  | reload : find i h = some next → Steps s i next es out →
      Steps s i h (.reload :: es) out

theorem exactTrace (nn : s.notNull = true) (valid : Valid s h)
    (run : Steps s i h es out) :
    es.foldl (update i) (h.objects i).column.isSome = (out.objects i).column.isSome := by
  induction run with
  | done => rfl
  | write rest ih =>
    rw [List.foldl_cons, ← ih valid]
    simp [update, put, assign]
    split <;> simp_all
  | save eq rest ih =>
    rw [List.foldl_cons]
    rename_i h ok next es out
    cases ok with
    | false => rw [failed eq] at ih; exact ih valid
    | true =>
      rw [← ih (saveValid valid eq)]
      simp only [RecordHeap.save] at eq
      split at eq <;> simp_all [update,put]
      subst next; simp
  | reload eq rest ih =>
    rename_i h next es out
    unfold find at eq
    cases e : h.db i with
    | none => simp [e] at eq
    | some value =>
      simp [e] at eq
      subst_vars
      rw [List.foldl_cons, ← ih valid]
      cases value with
      | none => exact False.elim (valid i nn e)
      | some x => simp [update,put]

theorem normal {c : Param.Certificate} (ok : Param.accepts c = true)
    (nn : s.notNull = true) (valid : Valid s h) (run : Steps s i h es out)
    (st n) :
    (∃ x, Allows (reader i out c.key) (n+3) c.ir st (.normal (.str x)) st) ↔
    es.foldl (update i) (h.objects i).column.isSome = true := by
  rw [exactTrace nn valid run]
  simp only [BoundRead.precise ok]
  cases e : (out.objects i).column <;> simp [readColumn,e]
end TraceRead
#print axioms TraceRead.normal
namespace MayAlias
open TraceRead Body RecordHeap
inductive Effect where
  | definite (e : Event)
  | possible (v : Option String)

inductive Covers : List Effect → List Event → Prop where
  | nil : Covers [] []
  | definite : Covers as es → Covers (.definite e :: as) (e :: es)
  | possible : Covers as es → Covers (.possible v :: as) (.write j v :: es)

def transfer (i : Nat) (known : Bool) : Effect → Bool
  | .definite e => update i known e
  | .possible v => known && v.isSome

theorem lower (cov : Covers xs es) (prior : a = true → b = true)
    (ok : xs.foldl (transfer i) a = true) : es.foldl (update i) b = true := by
  induction cov generalizing a b with
  | nil => exact prior ok
  | definite rest ih =>
    apply ih _ ok
    rename_i e
    cases e with
    | attemptSave => exact prior
    | reload => exact fun _ => rfl
    | write => simp [transfer,update]; split <;> simp_all
  | possible rest ih =>
    apply ih _ ok
    simp [transfer,update]
    split <;> simp_all

theorem witness (i : Nat) (xs : List Effect) (a : Bool) :
    ∃ es, Covers xs es ∧ es.foldl (update i) a = xs.foldl (transfer i) a := by
  induction xs generalizing a with
  | nil => exact ⟨[], .nil,rfl⟩
  | cons x xs ih =>
    obtain ⟨es,cov,eq⟩ := ih (transfer i a x)
    cases x with
    | definite e => exact ⟨e :: es,.definite cov,eq⟩
    | possible v =>
      refine ⟨.write (if a then i else i+1) v :: es,.possible cov,?_⟩
      cases a <;> simpa [transfer,update] using eq

theorem stringOnly {c : Param.Certificate} (ok : Param.accepts c = true)
    (nn : s.notNull = true) (valid : Valid s h) (run : Steps s i h es out)
    (cov : Covers xs es) (init : a = true → (h.objects i).column.isSome = true)
    (safe : xs.foldl (transfer i) a = true) (st n) :
    ∃ x, Allows (reader i out c.key) (n+3) c.ir st (.normal (.str x)) st :=
  (TraceRead.normal ok nn valid run st n).2 (lower cov init safe)
end MayAlias
#print axioms MayAlias.stringOnly
#print axioms MayAlias.witness

open Lean TraceRead
def runTrace (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok rows := Json.parse raw >>= fromJson? (α := List Param.Certificate)
    | throw (IO.userError "invalid evidence")
  unless rows.length == 9 && rows.all Param.accepts do
    throw (IO.userError "wrong number or unsupported IR")
  let examples : List (List Event) :=
    [[], [.write 1 none], [.write 0 none], [.write 0 none, .attemptSave],
     [.write 0 none, .reload], [.write 0 none, .write 0 (some "new")]]
  let unknown : List (List MayAlias.Effect) :=
    [[.possible none], [.possible (some "x")], [.possible none, .possible (some "x")],
     [.possible none, .definite (.write 0 (some "x"))], [.possible none, .definite .reload]]
  IO.println (toJson (rows.map fun c => (c.key, (examples.map fun es =>
    es.foldl (update 0) true) ++ unknown.map (fun es => es.foldl (MayAlias.transfer 0) true)))).compress
#eval show IO Unit from do runTrace [← (IO.getEnv "TRACE_INPUT").map (·.getD "")]
