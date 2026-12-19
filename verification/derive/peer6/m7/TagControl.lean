import TagBuffer
open TagBuffer
namespace TagControl

inductive Exit where
  | done | jump | raised
  deriving DecidableEq, Lean.FromJson

inductive Body where
  | pure | leave | fail | unknown
  | choice (a b : Body)
  | seq (a b : Body)
  | cleanup (a b : Body)
  | bind (body : Body)
  | relay (body : Body)
  deriving Lean.FromJson

def catchHere : Exit → Exit
  | .jump => .done
  | e => e

def overrideExit (old : Exit) : Exit → Exit
  | .done => old
  | e => e

-- bind owns a fresh inline block. relay passes the current block along.
inductive Eval : Body → Exit → Prop where
  | pure : Eval .pure .done
  | leave : Eval .leave .jump
  | fail : Eval .fail .raised
  | unknown : Eval .unknown e
  | left : Eval a e → Eval (.choice a b) e
  | right : Eval b e → Eval (.choice a b) e
  | next : Eval a .done → Eval b e → Eval (.seq a b) e
  | stop : Eval a e → e ≠ .done → Eval (.seq a b) e
  | cleanup : Eval a e → Eval b f → Eval (.cleanup a b) (overrideExit e f)
  | bind : Eval a e → Eval (.bind a) (catchHere e)
  | relay : Eval a e → Eval (.relay a) e

def exits : Body → List Exit
  | .pure => [.done]
  | .leave => [.jump]
  | .fail => [.raised]
  | .unknown => [.done,.jump,.raised]
  | .choice a b => exits a ++ exits b
  | .seq a b => (exits a).flatMap fun e => if e == .done then exits b else [e]
  | .cleanup a b => (exits a).flatMap fun e => (exits b).map (overrideExit e)
  | .bind a => (exits a).map catchHere
  | .relay a => exits a

theorem sound (r : Eval a e) : e ∈ exits a := by
  induction r with
  | pure | leave | fail => simp [exits]
  | @unknown x => cases x <;> simp [exits]
  | left _ ih => exact List.mem_append_left _ ih
  | right _ ih => exact List.mem_append_right _ ih
  | next _ _ x y => exact List.mem_flatMap.mpr ⟨_,x,by simpa using y⟩
  | stop _ ne x => exact List.mem_flatMap.mpr ⟨_,x,by simp [ne]⟩
  | cleanup _ _ x y => exact List.mem_flatMap.mpr ⟨_,x,List.mem_map.mpr ⟨_,y,rfl⟩⟩
  | bind _ x => exact List.mem_map.mpr ⟨_,x,rfl⟩
  | relay _ x => exact x

theorem complete (a : Body) : ∀ {e}, e ∈ exits a → Eval a e := by
  induction a with
  | pure => simp [exits,Eval.pure]
  | leave => simp [exits,Eval.leave]
  | fail => simp [exits,Eval.fail]
  | unknown => exact fun _ => .unknown
  | choice a b ia ib =>
    intro e h
    exact (List.mem_append.mp h).elim (fun m => .left (ia m)) (fun m => .right (ib m))
  | seq a b ia ib =>
    intro e h
    obtain ⟨x,hx,he⟩ := List.mem_flatMap.mp h
    by_cases eq : x = .done
    · subst x
      exact .next (ia hx) (ib (by simpa using he))
    · simp [eq] at he
      subst e
      exact .stop (ia hx) eq
  | cleanup a b ia ib =>
    intro e h
    obtain ⟨x,hx,he⟩ := List.mem_flatMap.mp h
    obtain ⟨y,hy,rfl⟩ := List.mem_map.mp he
    exact .cleanup (ia hx) (ib hy)
  | bind a ia =>
    intro e h
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp h
    exact .bind (ia hx)
  | relay a ia => exact fun h => .relay (ia h)

def supported : Body → Bool
  | .unknown => false
  | .seq a b | .choice a b | .cleanup a b => supported a && supported b
  | .bind a | .relay a => supported a
  | _ => true

def admit (a : Body) := supported a && (exits a).contains .done && !(exits a).contains .jump

inductive Result (a : Body) (input : Value) : Value → Prop where
  | completed : Eval a .done → Finish true input v → Result a input v
  | bypass : Eval a .jump → Result a input v

theorem normalResult (ok : check l = true) (h : admit a = true)
    (r : Result a input v) : denotes l v := by
  cases r with
  | completed _ ret => exact normal ok ret
  | bypass jump => simp [admit,sound jump] at h
#print axioms normalResult
end TagControl
open TagControl
#print axioms complete
def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Body))
  IO.println (Lean.toJson (rows.map admit)).compress
