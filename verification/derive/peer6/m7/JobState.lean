import JobExit
open JobExit
namespace JobState

-- The state after the block can differ from the block exit state.
structure Sem (S V : Type) where
  world : World S V
  rowsAt : S → V → Prop
  unwind : String → S → V → S → Prop

variable {S V : Type} {m : Sem S V}
inductive Exit (m : Sem S V) : Plan → S → V → S → Prop where
  | bare : Exit m .bare s m.world.nilValue s
  | system : m.world.system s v t → Exit m .system s v t
  | execute : m.world.execute s v t → Exit m .execute s v t
  | left : Exit m l s v t → Exit m (.branch l r) s v t
  | right : Exit m r s v t → Exit m (.branch l r) s v t
  | effect : Exit m p mid v t → Exit m (.prefixEffect p) s v t
  | forward : Exit m p mid v post → m.unwind k post v t → Exit m (.forward k p) s v t

def allow (m : Sem S V) (s : S) (v : V) : Shape → Prop
  | .null => v = m.world.nilValue
  | .success => v = m.world.trueValue
  | .rows => m.rowsAt s v

structure Rules (m : Sem S V) : Prop where
  system : ∀ s v t, m.world.system s v t → v = m.world.trueValue
  sql : ∀ s v t, m.world.execute s v t → m.rowsAt t v

theorem erase (e : Exit m p s v t) : Normal m.world p s v t := by
  induction e with
  | bare => exact .bare
  | system h => exact .system h
  | execute h => exact .execute h
  | left _ ih => exact .left ih
  | right _ ih => exact .right ih
  | effect _ ih => exact .effect ih
  | forward _ _ ih => exact .forward ih

end JobState
namespace JobState
-- A returned handle survives cleanup, while its row contents change.
def broken : Sem Bool Nat where
  world := { nilValue := 0, trueValue := 1, rows := (· = 2), system := fun _ _ _ => False, execute := fun _ v t => v = 2 ∧ t = true }
  rowsAt := fun s v => v = 2 ∧ s = true
  unwind := fun _ _ _ t => t = false

example : Rules broken ∧ Public broken.world ∧
    Exit broken (.forward "withShard" .execute) true 2 false ∧
    ¬ (∃ k ∈ infer (.forward "withShard" .execute), allow broken false 2 k) := by
  refine ⟨⟨by simp [broken],fun _ _ _ h => h⟩,
    ⟨by simp [broken],fun _ _ _ h => h.1⟩,
    .forward (mid := true) (post := true) (.execute ⟨rfl,rfl⟩) rfl,?_⟩
  simp [infer,allow,broken]

-- A local frame condition for a single enclosing forward is enough.
theorem lift (inner : Exit m p mid v post)
    (valid : ∃ k ∈ infer p, allow m post v k)
    (u : m.unwind key post v t)
    (frame : Shape.rows ∈ infer p → m.unwind key post v t → m.rowsAt post v → m.rowsAt t v) :
    Exit m (.forward key p) s v t ∧ ∃ k ∈ infer (.forward key p), allow m t v k := by
  obtain ⟨k,h,a⟩ := valid
  refine ⟨.forward inner u,k,h,?_⟩
  cases k with
  | null | success => exact a
  | rows => exact frame h u a
end JobState
namespace JobState
def required : Plan → List String
  | .branch l r => required l ++ required r
  | .prefixEffect t => required t
  | .forward k t => (if Shape.rows ∈ infer t then [k] else []) ++ required t
  | _ => []

def Stable (m : Sem S V) (k : String) :=
  ∀ s v t, m.unwind k s v t → m.rowsAt s v → m.rowsAt t v

theorem selective (rules : Rules m) (e : Exit m p s v t)
    (live : ∀ k ∈ required p, Stable m k) : ∃ k ∈ infer p, allow m t v k := by
  induction e with
  | bare => exact ⟨.null,by simp [infer],rfl⟩
  | system h => exact ⟨.success,by simp [infer],rules.system _ _ _ h⟩
  | execute h => exact ⟨.rows,by simp [infer],rules.sql _ _ _ h⟩
  | effect _ ih => exact ih live
  | left _ ih =>
    obtain ⟨k,h,d⟩ := ih (fun k mem => live k (by simp [required,mem]))
    exact ⟨k,by simp [infer,h],d⟩
  | right _ ih =>
    obtain ⟨k,h,d⟩ := ih (fun k mem => live k (by simp [required,mem]))
    exact ⟨k,by simp [infer,h],d⟩
  | @forward p mid v post key t s inner u ih =>
    have good := ih (fun k mem => live k (by simp [required,mem]))
    exact (lift (s := s) inner good u (fun h => live key (by simp [required,h]) _ _ _)).2
#print axioms selective
end JobState

structure Entry where
  owner : String
  plan : Plan
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Entry))
  let ds := rows.map fun r => (r.owner,JobState.required r.plan)
  unless ds == [("::MastodonSyncListJob",[]),("::ResticJob",[]),
      ("::WalCheckpointJob",["withShard","checkpoint"])] do throw (IO.userError "frame")
  IO.println (Lean.toJson ds).compress
