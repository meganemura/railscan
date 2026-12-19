import ConstructorSetCore
namespace ConstructorReturn
open ConstructorSet

structure Contract where
  key : Row
  domain : List String
  result : List String
  blockArgs : Option (List String)
  deriving Lean.FromJson

def check (c : Contract) :=
  ConstructorSet.check c.key && c.key.present && !c.domain.isEmpty &&
    c.domain == c.result &&
    match c.key.source with
    | .plain => c.domain.length == 1 && c.blockArgs == some c.domain
    | .delegated => c.blockArgs.isNone
    | _ => false

variable {S V : Type}
structure Machine (S V : Type) where
  alloc : String → S → V → S → Prop
  callback : V → S → V → S → Prop
  save : V → S → Bool → S → Prop
  install : V → S → V → S → Prop
  writer : V → S → V → S → Prop

-- Visible effects may differ at every step. A break escaping the call
-- is not ordinary completion of the callback.
inductive Init (m : Machine S V) (x : V) : S → List V → S → Prop where
  | skip : Init m x s [] s
  | yieldOne : m.callback x s ignored t → Init m x s [x] t

inductive Finish (m : Machine S V) (x : V) : Method → S → S → Prop where
  | build : m.install x s ignored t → Finish m x .build s t
  | create : m.save x s saved u → m.install x u ignored t → Finish m x .create s t
  | bang : m.save x s true u → m.install x u ignored t → Finish m x .bang s t

inductive Run (m : Machine S V) (c : Contract) : S → List V → V → S → Prop where
  | standard : c.key.source = .plain → k ∈ c.domain → m.alloc k s x u →
      Init m x u calls v → Finish m x c.key.method v t → Run m c s calls x t
  | delegate : c.key.source = .delegated → k ∈ c.domain → m.alloc k s x u →
      m.writer x u y t → Run m c s [] y t

def Accept (has : V → String → Prop) (xs : List String) (x : V) :=
  ∃ k ∈ xs, has x k

theorem sound {m : Machine S V} {c s calls y t}
    (ok : check c = true) (run : Run m c s calls y t)
    (has : V → String → Prop)
    (freshType : ∀ k a x b, m.alloc k a x b → has x k)
    (writer : ∀ x a z b, m.writer x a z b → z = x) :
    Accept has c.result y ∧
    ∀ v ∈ calls, v = y ∧ ∃ args, c.blockArgs = some args ∧ Accept has args v := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  have eq := ok.1.2
  rw [← eq]
  cases run with
  | standard key member made init _ =>
    have ty := freshType _ _ _ _ made
    have link := ok.2
    simp only [key,Bool.and_eq_true,beq_iff_eq] at link
    refine ⟨⟨_,member,ty⟩,?_⟩
    cases init with
    | skip => simp
    | yieldOne =>
      intro v hv
      simp only [List.mem_singleton] at hv
      subst v
      exact ⟨rfl,_,link.2,_,member,ty⟩
  | delegate _ member made assigned =>
    rw [writer _ _ _ _ assigned]
    exact ⟨⟨_,member,freshType _ _ _ _ made⟩,by simp⟩

#print axioms sound
-- The surrounding call expression may also evaluate to the payload
-- of a nonlocal break. A prior block type of void does not bound it.
inductive Call (m : Machine S V) (c : Contract)
    (escape : S → V → S → Prop) : S → V → S → Prop where
  | normal : Run m c s args x t → Call m c escape s x t
  | stop : escape s x t → Call m c escape s x t

theorem expression {m : Machine S V} {c s y t escape}
    (ok : check c = true) (run : Call m c escape s y t)
    (has : V → String → Prop)
    (freshType : ∀ k a x b, m.alloc k a x b → has x k)
    (writer : ∀ x a z b, m.writer x a z b → z = x)
    (extra : List String)
    (breaks : ∀ x u, escape s x u → Accept has extra x) :
    Accept has (c.result ++ extra) y := by
  cases run with
  | normal r =>
    obtain ⟨k,h,v⟩ := (sound ok r has freshType writer).1
    exact ⟨k,List.mem_append_left _ h,v⟩
  | stop r =>
    obtain ⟨k,h,v⟩ := breaks _ _ r
    exact ⟨k,List.mem_append_right _ h,v⟩

theorem required {m : Machine S V} {c s escape} {has : V → String → Prop}
    (safe : ∀ x u, Call m c escape s x u → Accept has c.result x) :
    ∀ x u, escape s x u → Accept has c.result x :=
  fun x u h => safe x u (.stop h)

#print axioms expression
#print axioms required
end ConstructorReturn
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ConstructorReturn.Contract)
    | throw (IO.userError "invalid contracts")
  IO.println (toJson (rows.map ConstructorReturn.check)).compress
