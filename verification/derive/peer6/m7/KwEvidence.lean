import Lean.Data.Json
namespace KwEvidence

structure Position where
  line : Nat
  deriving Lean.FromJson

structure Call where
  start : Position
  method_name : String
  kind : String
  receiver_type : String
  return_type : String
  method_decls : Option (List String)
  deriving Lean.FromJson

def target (r : Call) := r.receiver_type ++ "#" ++ r.method_name

def eligible (r : Call) :=
  r.kind == "typed" && r.receiver_type == "::Sample" &&
  r.method_decls == some [target r] &&
  ["::String","::ActiveSupport::SafeBuffer"].contains r.return_type

def project (r : Call) : Option (String × String) :=
  if eligible r then some (target r,r.return_type) else none

theorem origin (accepted : project r = some (name,ty)) :
    r.kind = "typed" ∧ r.method_decls = some [name] ∧ ty = r.return_type := by
  unfold project at accepted
  split at accepted
  next h =>
    simp only [eligible,Bool.and_eq_true,beq_iff_eq] at h
    cases accepted
    exact ⟨h.1.1.1,h.1.2,rfl⟩
  next => contradiction

theorem recovery (failed : r.kind = "error") : project r = none := by
  simp [project,eligible,failed]

def compareRows (a b : List Call) :=
  a.length == b.length && (a.zip b).all fun (x,y) =>
    x.start.line == y.start.line && x.method_name == y.method_name &&
    x.kind == y.kind && project x == project y

theorem preserved (h : compareRows a b = true) (pair : (x,y) ∈ a.zip b)
    (prior : project x = some result) : project y = some result := by
  have eq := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).2 _ pair
  exact (beq_iff_eq.mp (Bool.and_eq_true_iff.mp eq).2).symm.trans prior

structure Signature where
  name : String
  decoded : List String
  deriving Lean.FromJson

def agrees (ss : List Signature) (r : Call) :=
  let matchesForCall := ss.filter (fun s => s.name == r.method_name)
  !matchesForCall.isEmpty && matchesForCall.all fun s =>
    match s.decoded with
    | [t] => t.endsWith (" -> " ++ r.return_type)
    | _ => false

structure Batch where
  old : List Call
  split : List Call
  generic : List Call
  narrow : List Call
  deriving Lean.FromJson
#print axioms preserved
#print axioms origin
end KwEvidence

open KwEvidence
def main (args : List String) : IO Unit := do
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Batch))
  let ss ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (args.drop 1).head!) >>= Lean.fromJson? (α := List Signature))
  unless ss.length == 84 do throw (IO.userError "inventory")
  for (c,i) in b.split.zipIdx do
    unless c.start.line == i + 3 do throw (IO.userError "line")
    if eligible c then
      unless agrees ss c && !agrees ss { c with return_type := "untyped" } do
        throw (IO.userError "return")
    else unless c.kind == "error" do throw (IO.userError "unclassified")
  unless b.old.length == 65 && (b.old.filterMap project).length == 54 &&
      compareRows b.old b.split && !compareRows b.old b.generic && !compareRows b.old b.narrow do
    throw (IO.userError "calls")
  IO.println "54 eligible, 11 withheld"
