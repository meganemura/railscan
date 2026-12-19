import Lean.Data.Json
namespace BranchExit

inductive Kind where
  | yes | no | absent | text | other
  deriving Lean.FromJson, DecidableEq

def falsy (v : Kind) : Bool := v == .no || v == .absent

inductive Expr where
  | source (idx : Nat)
  | both (test rest : Expr)
  | choice (left right : Expr)
  deriving Lean.FromJson

abbrev Env := Array (List Kind)

inductive Run (env : Env) : Expr → Kind → Prop where
  | src : env[i]? = some xs → v ∈ xs → Run env (.source i) v
  | stop : Run env t v → falsy v = true → Run env (.both t r) v
  | next : Run env t u → falsy u = false → Run env r v → Run env (.both t r) v
  | left : Run env l v → Run env (.choice l r) v
  | right : Run env r v → Run env (.choice l r) v

def bound (env : Env) : Expr → List Kind
  | .source i => (env[i]?).getD []
  | .both t r => (bound env t).filter falsy ++ bound env r
  | .choice l r => bound env l ++ bound env r

def complete (env : Env) : Expr → Bool
  | .source i => !((env[i]?).getD []).isEmpty
  | .both t r | .choice t r => complete env t && complete env r

theorem sound (run : Run env e v) : v ∈ bound env e := by
  induction run with
  | src h m => simp [bound,h,m]
  | stop _ h ih => exact List.mem_append_left _ (List.mem_filter.mpr ⟨ih,h⟩)
  | next _ _ _ _ ih => exact List.mem_append_right _ ih
  | left _ ih => exact List.mem_append_left _ ih
  | right _ ih => exact List.mem_append_right _ ih

structure Input where
  env : Env
  expr : Expr
  allowed : List Kind
  deriving Lean.FromJson

def valid (x : Input) :=
  complete x.env x.expr && (bound x.env x.expr).all (x.allowed.contains ·)

theorem normal (ok : valid x = true) (run : Run x.env x.expr v) : v ∈ x.allowed :=
  List.contains_iff_mem.mp (List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 v (sound run))

#print axioms normal
end BranchExit

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let samples ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List BranchExit.Input))
  IO.println (Lean.toJson (samples.map BranchExit.valid)).compress
