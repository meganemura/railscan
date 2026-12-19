import ForwardFrameCore
namespace FrameContract
open ForwardFrame BlockFrame
structure Row where
  edge : Edge
  names : List String
  outputs : List (List String)
  result : List String
  deriving Lean.FromJson

def accepts (r : Row) :=
  check r.edge && r.names == r.edge.targets.map Target.name &&
  r.outputs.length == r.names.length && r.outputs.all fun xs =>
    !xs.isEmpty && xs.all fun x => r.result.contains x

variable {B S V : Type}
def Covers (has : V → String → Prop) (x : V) (ty : List String) :=
  ∃ n ∈ ty, has x n

theorem sound {r : Row} {m : Sem B S V} {s w : S} {x : V} {b : B}
    (ok : accepts r = true) (h : Normal m r.edge b s x w)
    (has : V → String → Prop) (absent : B)
    (base : ∀ t u y v, (t : Target) ∈ r.edge.targets →
      Run m.start r.edge.setup absent s (t,u) →
      Run (m.body t.name) t.sites absent u (y,v) →
      ∃ ty, (t.name,ty) ∈ r.names.zip r.outputs ∧ Covers has y ty)
    (identity : ∀ t y v z a, m.finish t y v z a → z = y) :
    Covers has x r.result := by
  simp only [accepts,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at ok
  have noBlock := swapBlock ok.1.1.1 h absent
  cases noBlock with
  | apply start member body finish =>
    obtain ⟨ty,link,n,inside,typed⟩ := base _ _ _ _ member start body
    rw [identity _ _ _ _ _ finish]
    exact ⟨n,(ok.2 ty (List.of_mem_zip link).2).2 n inside,typed⟩
#print axioms sound
end FrameContract
open Lean FrameContract
def main (args : List String) : IO Unit := do
  let .ok rs := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Row)
    | throw (IO.userError "invalid rows")
  IO.println (toJson (rs.map accepts)).compress
