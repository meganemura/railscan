namespace TokenReturn
inductive Code where
  | exit (key : String)
  | effect (next : Code)
  | branch (yes no : Code)

def outputs : Code → List String
  | .exit name => [name]
  | .effect next => outputs next
  | .branch yes no => outputs yes ++ outputs no

-- Expressions in guards and statements can change the heap or raise.
-- No normal rule is applicable on a raised exit.
variable {S V : Type}
inductive Eval (resolve : String → V) (step : S → S → Prop)
    (guard : S → Bool → S → Prop) : Code → S → V → S → Prop where
  | exit : Eval resolve step guard (.exit key) s (resolve key) s
  | effect : step s u → Eval resolve step guard next u v t →
      Eval resolve step guard (.effect next) s v t
  | taken : guard s true u → Eval resolve step guard yes u v t →
      Eval resolve step guard (.branch yes no) s v t
  | skip : guard s false u → Eval resolve step guard no u v t →
      Eval resolve step guard (.branch yes no) s v t

theorem covers {resolve : String → V} {step guard code} {s : S} {v t}
    (run : Eval resolve step guard code s v t) :
    ∃ key ∈ outputs code, v = resolve key := by
  induction run with
  | exit => exact ⟨_,List.mem_cons_self ..,rfl⟩
  | effect _ _ ih => exact ih
  | taken _ _ ih =>
    obtain ⟨key,h,e⟩ := ih
    exact ⟨key,List.mem_append_left _ h,e⟩
  | skip _ _ ih =>
    obtain ⟨key,h,e⟩ := ih
    exact ⟨key,List.mem_append_right _ h,e⟩

-- Standard tap keeps the receiver even when the block's return differs.
inductive Tap (super : S → V → S → Prop) (block : S → V → S → Prop) :
    S → V → S → Prop where
  | normal : super s v u → block u ignored t → Tap super block s v t

theorem token {resolve : String → V} {step guard code block} {s : S} {v t}
    (verified : ∀ x ∈ outputs code, x = "STOP" ∨ x = "CONTINUE")
    (run : Tap (Eval resolve step guard code) block s v t) :
    v = resolve "STOP" ∨ v = resolve "CONTINUE" := by
  cases run with
  | normal before _ =>
    obtain ⟨key,h,eq⟩ := covers before
    rcases verified key h with rfl | rfl
    · exact Or.inl eq
    · exact Or.inr eq

theorem decision {resolve : String → V} {v}
    (distinct : resolve "STOP" ≠ resolve "CONTINUE")
    (ok : v = resolve "STOP" ∨ v = resolve "CONTINUE") :
    v ≠ resolve "STOP" ↔ v = resolve "CONTINUE" := by
  rcases ok with rfl | rfl <;> simp [distinct,Ne.symm distinct]
#print axioms token
#print axioms decision
end TokenReturn

namespace TokenReturn

structure Layout where
  refs : List String
  result : String
  declarations : List (String × String)
  deriving DecidableEq

def contract : Layout :=
  ⟨["::Loofah::Scrubber::STOP","::Loofah::Scrubber::CONTINUE"],"::Object",
    [("STOP","::Object"),("CONTINUE","::Object")]⟩

variable {S V : Type}
theorem reread {resolve : String → V} {step guard code block} {s : S} {v t}
    {layout : Layout} (read : layout = contract)
    (verified : ∀ x ∈ outputs code, x = "STOP" ∨ x = "CONTINUE")
    (run : Tap (Eval resolve step guard code) block s v t)
    (instanceOf : V → String → Prop)
    (stop : instanceOf (resolve "STOP") "::Object")
    (cont : instanceOf (resolve "CONTINUE") "::Object") :
    instanceOf v layout.result ∧
    ∃ key, ("::Loofah::Scrubber::" ++ key) ∈ layout.refs ∧
      (key,layout.result) ∈ layout.declarations ∧ v = resolve key := by
  subst layout
  rcases token verified run with h|h
  · subst v; exact ⟨stop,"STOP",by decide,by decide,rfl⟩
  · subst v; exact ⟨cont,"CONTINUE",by decide,by decide,rfl⟩

-- A declaration of Object by itself cannot imply the protocol.
example : ∃ x : Nat, (fun _ : Nat => True) x ∧ x ≠ 0 ∧ x ≠ 1 :=
  ⟨2,trivial,by decide,by decide⟩
#print axioms reread
end TokenReturn
