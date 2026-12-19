import Lean.Data.Json
open Lean
namespace ScopedCreate

structure Row where
  model : String
  proxy : String
  scope : String
  available : List String
  relation : String
  input : List String
  writer : List String
  keyword : List String
  result : String
  tailResult : Option String
  deriving FromJson

def check (r : Row) :=
  r.proxy == r.model ++ "::ActiveRecord_Associations_CollectionProxy" &&
  r.available.contains r.scope &&
  r.relation == r.model ++ "::ActiveRecord_Relation" &&
  !r.input.isEmpty && !r.input.contains "untyped" &&
  r.input == r.writer && r.writer == r.keyword &&
  r.result == r.model && r.tailResult.getD r.model == r.result

structure Sem (S V : Type) where
  has : S → V → String → Prop
  association : S → V → S → Prop
  applyScope : String → S → V → V → S → Prop
  argument : S → V → S → Prop
  create : S → V → V → V → S → Prop

variable {S V : Type} {m : Sem S V} {r : Row}

structure API (m : Sem S V) (r : Row) : Prop where
  load : ∀ s p t, m.association s p t → m.has t p r.proxy
  viaScope : ∀ t p q u, m.has t p (r.model ++ "::ActiveRecord_Associations_CollectionProxy") →
    r.scope ∈ r.available → m.applyScope r.scope t p q u →
    m.has u q (r.model ++ "::ActiveRecord_Relation")
  argument : ∀ u a w, m.argument u a w → ∃ k ∈ r.input, m.has w a k
  stable : ∀ u a w q, m.has u q r.relation → m.argument u a w → m.has w q r.relation
  bang : ∀ w q a v z, m.has w q r.relation →
    (∃ k ∈ r.keyword, m.has w a k) → m.create w q a v z → m.has z v r.model

theorem normal (ok : check r = true) (api : API m r)
    (load : m.association s p t) (scope : m.applyScope r.scope t p q u)
    (arg : m.argument u a w) (call : m.create w q a v z) :
    (∃ k ∈ r.writer, m.has w a k) ∧ m.has z v r.result ∧
    ∀ ty, r.tailResult = some ty → m.has z v ty := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,List.contains_iff_mem] at ok
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨proxy,available⟩,rel⟩,_⟩,_⟩,input⟩,writer⟩,result⟩,tailEq⟩ := ok
  have hp := api.load _ _ _ load
  rw [proxy] at hp
  have hq := api.viaScope _ _ _ _ hp available scope
  rw [← rel] at hq
  have ha := api.argument _ _ _ arg
  rw [input] at ha
  refine ⟨ha,?_⟩
  rw [writer] at ha
  have hv := api.bang _ _ _ _ _ (api.stable _ _ _ _ hq arg) ha call
  rw [← result] at hv
  refine ⟨hv,fun ty h => ?_⟩
  rw [h] at tailEq
  change ty = r.result at tailEq
  exact tailEq.symm ▸ hv
#print axioms normal
end ScopedCreate

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ScopedCreate.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map ScopedCreate.check)).compress
