import Terminal
import Translation
open Body Translation
namespace Chain
theorem getRun (s : State) : (get : M State).run s = (.ok s,s) := rfl
theorem modRun (s : State) (f : State → State) : (modify f : M Unit).run s = (.ok (),f s) := rfl
theorem invRun (s : State) : (invoke w k r args).run s =
    (finish (w.send k r args s.heap)).run s := rfl
theorem hit (s : State) : (finish (some (.ok x,h))).run s = (.ok x,{s with heap := h}) := rfl
theorem back (m : Map) : read (write m y x) y = x := by simp [Body.read,Body.write]


def program (x f y g : String) : Source :=
  .pair (.assign false y (.one f (.variable x))) (.one g (.variable y))

def Call (w : World) (k : String) (P Q : V → Map → Prop) :=
  ∀ a h v t, P a h → w.send k w.self [a] h = some (.ok v,t) → Q v t

theorem chain {P Q R : V → Map → Prop}
    (first : Call w f P Q) (second : Call w g Q R)
    (arg : P (read s.locals x) s.heap)
    (ok : observe w n (program x f y g) s = (.normal v,post)) :
    R v post.heap := by
  match n with
  | 0 | 1 | 2 | 3 => cases ok
  | n+4 =>
    unfold observe program at ok
    simp only [execute,List.forIn_cons,List.forIn_nil,List.mapM_cons,List.mapM_nil,
      bind_assoc,pure_bind,id_eq,Bool.false_eq_true,ite_false,Terminal.step,getRun,invRun] at ok
    cases e : w.send f w.self [read s.locals x] s.heap with
    | none => rw [e] at ok; cases ok
    | some a =>
      obtain ⟨o,h⟩ := a
      rw [e] at ok
      cases o with
      | error => cases ok
      | ok b =>
        simp only [hit,modRun,back] at ok
        cases j : w.send g w.self [b] h with
        | none => rw [j] at ok; cases ok
        | some ans =>
          obtain ⟨z,t⟩ := ans
          rw [j] at ok
          cases z with
          | error => cases ok
          | ok out =>
            cases ok
            exact second _ _ _ _ (first _ _ _ _ arg e) j
#print axioms chain

structure Sig where
  arg : String
  ret : String
  deriving Lean.FromJson

structure Evidence where
  ir : Expr
  x : String
  f : String
  y : String
  g : String
  outer : Sig
  first : Sig
  second : Sig
  deriving Lean.FromJson

def check (a : Evidence) :=
  full (program a.x a.f a.y a.g) a.ir &&
  a.outer.arg == a.first.arg && a.first.ret == a.second.arg && a.second.ret == a.outer.ret

theorem certified (T : String → V → Map → Prop) (valid : check a = true)
    (first : Call w a.f (T a.first.arg) (T a.first.ret))
    (second : Call w a.g (T a.second.arg) (T a.second.ret))
    (arg : T a.outer.arg (read s.locals a.x) s.heap)
    (ok : Allows w n a.ir s (.normal v) post) : T a.outer.ret v post.heap := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at valid
  obtain ⟨⟨⟨fullOK,inp⟩,mid⟩,out⟩ := valid
  rw [inp] at arg
  rw [←mid] at second
  rw [←out]
  exact chain first second arg ((fullBridge w n _ a.ir fullOK s post _).mp ok).1
#print axioms certified
end Chain
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Chain.Evidence))
  IO.println (Lean.toJson (rows.map Chain.check)).compress
