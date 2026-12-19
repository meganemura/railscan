import GuardExit
namespace GuardBinding
open GuardExit
structure Binding where
  id : String
  witnessId : String
  owner : String
  name : String
  visibility : String
  neg : Bool
  early : Nat
  header : String
  lineText : String
  proof : Witness
  deriving Lean.FromJson

def render (b : Binding) :=
  let pre := if b.visibility == "private" then "  private def " else "  def "
  pre ++ b.name ++ ": () -> (" ++ String.intercalate " | " b.proof.result ++ ")"

def linked (b : Binding) :=
  b.id == b.witnessId && b.neg == b.proof.guardUnless &&
  b.early == b.proof.bareReturns &&
  b.proof.protectedOnly == (b.visibility == "protected") &&
  if b.proof.declared then
    (b.visibility == "private" || b.visibility == "public") &&
    (b.header == "class " ++ b.owner || b.header == "module " ++ b.owner) &&
    b.lineText == render b
  else b.header == "" && b.lineText == ""

def accept (b : Binding) := linked b && check b.proof

theorem valid {b : Binding} {S : Type} {g a s v t}
    (ok : accept b = true)
    (api : ∀ (u : S) (r : String) (z : S), a u r z → r = "::ActiveModel::Error")
    (run : Normal b.proof g a s v t) :
    v ∈ b.proof.result ∧ b.id = b.witnessId ∧
    (b.proof.declared = true → b.lineText = render b) ∧
    (b.visibility = "protected" → b.lineText = "") := by
  simp only [accept, Bool.and_eq_true] at ok
  have h := sound ok.2 api run
  refine ⟨h.1, ?_⟩
  have l := ok.1
  cases eq : b.proof.declared <;> simp [linked, eq] at l ⊢
  · exact ⟨l.1.1.1.1,fun _ => l.2.2⟩
  · refine ⟨l.1.1.1.1,l.2.2,fun hp => ?_⟩
    have no := h.2 (by simpa [hp] using l.1.2)
    simp [eq] at no
#print axioms valid
open Lean
#eval show IO Unit from do
  let .ok bs := Json.parse (← IO.FS.readFile "cases.json") >>= fromJson? (α := List Binding)
    | throw (IO.userError "invalid")
  IO.println (toJson (bs.map accept)).compress
end GuardBinding

namespace GuardBinding

def complete (ids : List String) (bs : List Binding) :=
  decide ids.Nodup && (bs.map Binding.id == ids) && bs.all accept

theorem covered {ids bs} (ok : complete ids bs = true) {id : String} (mem : id ∈ ids) :
    ∃ b ∈ bs, b.witnessId = id ∧ accept b = true := by
  simp only [complete, Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at ok
  rw [← ok.1.2] at mem
  obtain ⟨b,hb,e⟩ := List.mem_map.mp mem
  have good := ok.2 b hb
  refine ⟨b,hb,?_,good⟩
  simp only [accept, linked, Bool.and_eq_true, beq_iff_eq] at good
  exact good.1.1.1.1.1.symm.trans e

#print axioms covered
open Lean
#eval show IO Unit from do
  let .ok bs := Json.parse (← IO.FS.readFile "bindings.json") >>= fromJson? (α := List Binding)
    | throw (IO.userError "invalid")
  let .ok ids := Json.parse (← IO.FS.readFile "ids.json") >>= fromJson? (α := List String)
    | throw (IO.userError "invalid inventory")
  let rows := bs
  let cuts := (List.range rows.length).map (fun i => rows.eraseIdx i)
  let copies := (List.range rows.length).map (fun i => rows ++ rows.drop i)
  IO.println (toJson ((rows :: rows.reverse :: cuts ++ copies).map (complete ids))).compress
end GuardBinding
