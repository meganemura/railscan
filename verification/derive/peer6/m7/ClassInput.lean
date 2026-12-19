import PermitInputCore
import BookFormCore
namespace ClassInput

structure Slot where
  key : String
  atoms : List String
  deriving Lean.FromJson

inductive Proof where
  | literals (site : VirtualWriter.Site)
  | forwarded (row : PermitInput.Row)
  | book (cases : List BookForm.Evidence)
  deriving Lean.FromJson

structure Call where
  id : String
  owner : String
  method : String
  slots : List Slot
  param : Bool
  result : String
  proof : Proof
  deriving Lean.FromJson

def fits (slots : List Slot) (args : List ClosedInput.Argument) :=
  args.all fun a => slots.any fun s => s.key == a.key && s.atoms.contains a.atom

def specific (c : Call) :=
  match c.proof with
  | .literals site => !c.param && VirtualWriter.accepts site &&
      site.packet.evidence.owner == c.owner && fits c.slots site.packet.args
  | .forwarded row =>
    PermitInput.check row && row.site.packet.evidence.owner == c.owner &&
    c.result == row.returns &&
    match row.route with
    | .direct => c.param && c.method == "create!"
    | .firstRun => c.param && c.method == "new"
    | .fixture => !c.param && c.method == "new" && fits c.slots row.site.packet.args
  | .book cases => c.param && c.owner == "::Book" && c.method == "new" &&
      !cases.isEmpty && cases.all (fun r => BookForm.check r && r.result == c.result)

def check (c : Call) :=
  ["new","create","create!"].contains c.method &&
  c.result == (if c.method == "new" then c.owner ++ " & " ++ c.owner ++ "::_Unsaved" else c.owner) &&
  specific c

theorem keyword {c : Call} (ok : check c = true) (h : c.proof = .literals s)
    (m : a ∈ s.packet.args) :
    ∃ slot ∈ c.slots, slot.key = a.key ∧ a.atom ∈ slot.atoms := by
  simp only [check,specific,h,Bool.and_eq_true,fits,List.all_eq_true,
    List.any_eq_true,beq_iff_eq,List.contains_iff_mem] at ok
  exact ok.2.2 a m

structure Expected where
  id : String
  owner : String
  method : String
  route : String
  args : List (String × String)
  deriving Lean.FromJson, DecidableEq

def reference (c : Call) : Expected :=
  match c.proof with
  | .literals site => ⟨c.id,c.owner,c.method,"literal",PermitInput.shape site.packet.args⟩
  | .book cases => ⟨c.id,c.owner,c.method,"book",cases.flatMap (fun r => PermitInput.shape r.form.args)⟩
  | .forwarded r =>
    let route := match r.route with
      | .direct => "direct"
      | .firstRun => "firstRun"
      | .fixture => "fixture"
    ⟨c.id,c.owner,c.method,route,[]⟩

structure Batch where
  inventory : List Expected
  calls : List Call
  deriving Lean.FromJson

def complete (b : Batch) :=
  b.calls.map reference == b.inventory && decide (b.inventory.map Expected.id).Nodup && b.calls.all check

theorem every {b : Batch} (ok : complete b = true) (h : i ∈ b.inventory) :
    ∃ c ∈ b.calls, reference c = i ∧ check c = true := by
  simp only [complete,Bool.and_eq_true,beq_iff_eq,List.all_eq_true] at ok
  rw [← ok.1.1] at h
  obtain ⟨c,m,eq⟩ := List.mem_map.mp h
  exact ⟨c,m,eq,ok.2 c m⟩
#print axioms every
#print axioms keyword
end ClassInput
open Lean
def main (args : List String) : IO Unit := do
  let .ok batches := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List ClassInput.Batch)
    | throw (IO.userError "bad batches")
  IO.println (toJson (batches.map ClassInput.complete)).compress
