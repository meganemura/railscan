import RaiseTail
open Body ExitContract
namespace RaiseChain

def clean (w : World) (e : Expr) := ∀ n s, Early (eval w n e) s (fun _ => False)

theorem selfClean (w : World) : clean w (.node "self" "" []) := by
  intro n s v t h
  cases n <;> cases h

def send0 (safe : Bool) (k : String) (r : Expr) :=
  Expr.node (if safe then "safe_call" else "call") k [r]

theorem callClean (base : clean w r) (safe : Bool) (k : String) :
    clean w (send0 safe k r) := by
  intro n s v t h
  cases n with
  | zero => cases h
  | succ n =>
    have eq : eval w (n+1) (send0 safe k r) =
        (eval w n r >>= fun x => if safe then
          match x with
          | .null => pure V.null
          | _ => invoke w k x []
        else invoke w k x []) := by
      cases safe with
      | false => rfl
      | true =>
        change (eval w n r >>= fun recv => do
          if "safe_call" == "safe_call" || "safe_call" == "safe_setter" then
            if let .null := recv then return .null
          let args ← ([] : List Expr).mapM (eval w n)
          if "safe_call".endsWith "setter" then
            let _ ← invoke w k recv args
            let some x := args.getLast? | throw .unknown
            return x
          invoke w k recv args) = _
        apply congrArg (fun f : V → M V => eval w n r >>= f)
        have suffix : "safe_call".endsWith "setter" = false := by
          apply Bool.eq_false_iff.mpr
          intro hyp
          have he := String.Slice.endsWith_string_iff.mp hyp
          simp at he
          exact (by decide : ¬ (['s','e','t','t','e','r'] <:+ ['s','a','f','e','_','c','a','l','l'])) he
        funext recv; cases recv <;> simp [suffix]
    rw [eq,Terminal.step] at h
    cases er : (eval w n r).run s with
    | mk a u =>
      rw [er] at h
      cases a with
      | error e => cases h; exact base n s v t er
      | ok x =>
        have impossible : (invoke w k x []).run u ≠ (.error (.ret v),t) := by
          change (finish (w.send k x [] u.heap)).run u ≠ _
          generalize w.send k x [] u.heap = answer
          match answer with
          | none | some (.error _,_) | some (.ok _,_) => intro bad; cases bad
        cases safe with
        | false => exact impossible h
        | true => cases x <;> first | exact impossible h | cases h

def body (a b c k cls make msg : String) :=
  Expr.node "seq" "" [send0 true c (send0 false b (send0 false a (.node "self" "" []))),
    .node "raise" k [RaiseTail.construct cls make msg]]

theorem never (permit : w.permits k w.self = true) :
    Bound w n (body a b c k cls make msg) s (fun _ => False) := by
  match n with
  | 0 | 1 => intro v t h; cases h.1
  | n+2 =>
    let x := send0 true c (send0 false b (send0 false a (.node "self" "" [])))
    have pre : Early (TailExit.sequence (eval w (n+1)) [x]) s (fun _ => False) := by
      have same : TailExit.sequence (eval w (n+1)) [x] = eval w (n+1) x := by
        simp [TailExit.sequence]
      rw [same]
      exact callClean (callClean (callClean (selfClean w) false a) false b) true c _ _
    exact RaiseTail.seq permit pre fun _ u _ => RaiseTail.noRetConstruct w u n cls make msg
#print axioms never
end RaiseChain

namespace RaiseChain
-- A successful dispatch of the fallback must be simulated by a normal
-- outcome of the selected definition. No assumption on the exceptional heap.
theorem absent {callee : World}
    (permit : callee.permits k callee.self = true)
    (link : ∀ x u, (eval caller n rhs).run s = (.ok x,u) →
      ∃ fuel start post, Allows callee fuel (body a b c k cls make msg) start (.normal x) post) :
    (eval caller n rhs).run s ≠ (.ok v,t) := by
  intro h
  obtain ⟨_,_,_,run⟩ := link v t h
  exact never permit _ _ run
#print axioms absent
end RaiseChain
