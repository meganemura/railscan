import FinderRoute
namespace FinderKeys

inductive Kind where
  | scalar | array
  deriving Lean.FromJson, DecidableEq

inductive Change where
  | other | set (value : Kind) | unknown
  deriving Lean.FromJson

def initial (id : Bool) (query : Kind) := if id then Kind.scalar else query

inductive Step : Change → Kind → Kind → Prop
  | preserve : Step .other k k
  | set : Step (.set k) old k
  | havoc : Step .unknown old k

inductive Flow : List Change → Kind → Kind → Prop
  | done : Flow [] k k
  | next : Step c k t → Flow rest t u → Flow (c::rest) k u

def transfer (safe : Bool) : Change → Bool
  | .other => safe
  | .set k => k == .scalar
  | .unknown => false

theorem scalar {id : Bool} (path : Flow ops (initial id query) arg)
    (checked : ops.foldl transfer id = true) : arg = .scalar := by
  have keep {changes : List Change} {v k : Kind} {b : Bool} (h : Flow changes k v)
      (start : b = true → k = .scalar) (ok : changes.foldl transfer b = true) : v = .scalar := by
    induction h generalizing b with
    | done => exact start ok
    | next e _ ih =>
      refine ih (b := transfer b _) ?_ ok
      cases e <;> simp [transfer] <;> assumption
  exact keep path (by intro eq; simp [initial,eq]) checked
end FinderKeys

namespace FinderKeys
open FinderRoute StoryFinder

structure Plan where
  idKey : Bool
  changes : List Change
  deriving Lean.FromJson

def safe (p : Plan) := p.changes.foldl transfer p.idKey

-- The second obligation is genuine when key shape is not known.
theorem guarded {S : Type} {live : S → Prop} {eff : S → S → Prop}
    {fetch : S → S → Result → Prop} {finish : S → Result → Prop}
    (run : NormalRead live eff fetch finish r)
    (explain : ∀ i j, AfterAdmin live eff i j → fetch i j .many →
      ∃ p q k, Flow p.changes (initial p.idKey q) k ∧
        k ≠ .scalar ∧ (safe p = false → live j ∧ ¬finish j .many)) :
    r ≠ .many := by
  apply narrow run
  intro i j h f
  obtain ⟨p,q,k,path,arr,other⟩ := explain i j h f
  cases g : safe p with
  | true => exact False.elim (arr (scalar path g))
  | false => exact other g

theorem onlyScalar (p : Plan) :
    safe p = true ↔ ∀ q k, Flow p.changes (initial p.idKey q) k → k = .scalar := by
  constructor
  · exact fun ok _ _ path => scalar path ok
  · intro always
    let witness (b : Bool) : Kind := if b then .scalar else .array
    have reach (changes : List Change) (b : Bool) :
        Flow changes (witness b) (witness (changes.foldl transfer b)) := by
      induction changes generalizing b with
      | nil => exact .done
      | cons c cs ih =>
        refine .next (t := witness (transfer b c)) ?_ (ih _)
        cases c with
        | other => exact .preserve
        | unknown => exact .havoc
        | set k => cases k <;> exact .set
    have h := always .array _ (reach p.changes p.idKey)
    change witness (safe p) = .scalar at h
    cases e : safe p <;> simp [witness,e] at *
#print axioms guarded
#print axioms onlyScalar
end FinderKeys

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List FinderKeys.Plan))
  IO.println (Lean.toJson (rows.map FinderKeys.safe)).compress
