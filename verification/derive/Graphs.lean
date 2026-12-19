import Actions
namespace Graphs
structure Writer where
  options : List String
  shape : String
  symbol : String
  slot : String
  deriving Lean.FromJson
structure Flow where
  writers : List Writer
  reads : List String
  keyArg : String
  keyRet : String
  readArg : String
  readRet : String
  helperName : String
  helperOptions : String
  helperRet : String
  blockType : String
  withdrawn : Keys.Arm
  schemaOnly : Keys.Arm
  arms : List Keys.Arm
  deriving Lean.FromJson

def names (f : Flow) := f.writers.map Writer.symbol

def aligned (f : Flow) : Bool :=
  !f.reads.isEmpty && decide f.reads.Nodup &&
    decide (names f = f.reads)

theorem origin {f : Flow} (ok : aligned f = true) {s} (h : s ∈ f.reads) :
    ∃ w ∈ f.writers, w.symbol = s := by
  rw [← of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2] at h
  exact List.mem_map.mp h

def domain (f : Flow) := String.intercalate " | " ((names f).map (":" ++ ·))

inductive Cell where
  | month (s : String)
  | count (n : Nat)

def flatten (rows : List (String × Nat)) :=
  rows.flatMap (fun (s,n) => [Cell.month s,Cell.count n])

theorem cellOrigin {rows x} (h : x ∈ flatten rows) :
    ∃ p ∈ rows, x = Cell.month p.1 ∨ x = Cell.count p.2 := by
  simpa [flatten] using h

def admissible (w : Writer) :=
  (w.shape == "tally" || w.shape == "groupCount") &&
    (w.options == ["string","integer"] || w.options == ["string","integer","boolean"])

def helper (f : Flow) (a : List String) :=
  if ["write","blockReturns","monthCounts"].all a.contains &&
      f.writers.all admissible && f.blockType == "::Array[::String | ::Integer]" then
    [(f.helperName,domain f),
     (f.helperOptions,"{ graph_title: ::String, scale_y_divisions: ::Integer, ?extrapolate: bool }"),
     (f.helperRet,"bool?")]
  else []

theorem allCalls {f a} (h : helper f a ≠ []) {w} (mem : w ∈ f.writers) :
    admissible w = true := by
  unfold helper at h
  split at h
  · rename_i ok
    exact List.all_eq_true.mp (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2 w mem
  · contradiction

def extra (f : Flow) (a : List String) : List (String × String) :=
  if !aligned f || !a.contains "dispatch" then [] else
    helper f a ++ [(f.keyArg,domain f),(f.keyRet,"::String")] ++
    (if a.contains "stringCache" && a.contains "html_safe" then
       [(f.readArg,domain f),(f.readRet,"::ActiveSupport::SafeBuffer")] else []) ++
    (if a.contains "write" && a.contains "blockReturns" then
       f.writers.map (fun w => (w.slot,"bool?")) else [])

def check (prior : Keys.Arm) (f : Flow) (arm : Keys.Arm) :=
  let ids := [f.helperName,f.helperOptions,f.helperRet,f.keyArg,f.keyRet,f.readArg,f.readRet] ++ f.writers.map Writer.slot
  let add := extra f arm.available
  decide ids.Nodup && ids.all (fun id => prior.actual.contains (id,none)) &&
    decide (prior.actual.map (fun (id,t) => (id,t.or (add.lookup id))) = arm.actual)

theorem preserves {p f arm} (ok : check p f arm = true) {id t}
    (old : (id,some t) ∈ p.actual) : (id,some t) ∈ arm.actual := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  rw [← ok.2]
  exact List.mem_map.mpr ⟨_,old,rfl⟩

#print axioms cellOrigin
#print axioms allCalls
#print axioms origin
#print axioms preserves
end Graphs
open Lean
def Graphs.replay (args : List String) : IO (Graphs.Flow × List Bool) := do
  let [file,actions,pairs,keys] := args | throw (IO.userError "graphs actions pairs keys")
  let f ← IO.ofExcept (fromJson? (α := Graphs.Flow) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let b ← IO.ofExcept (fromJson? (α := Actions.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile actions))))
  let p ← IO.ofExcept (fromJson? (α := Pairs.Batch) (← IO.ofExcept (Json.parse (← IO.FS.readFile pairs))))
  let k ← IO.ofExcept (fromJson? (α := Keys.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile keys))))
  let some prior := p.arms.head? | throw (IO.userError "missing pairs")
  let some baseline := b.arms.head? | throw (IO.userError "missing actions")
  unless prior.available == ["schema","pluck","to_h","dispatch"] &&
      p.prior.available == ["dispatch","schema","stringEquality","find_by","find_by!"] &&
      baseline.available == ["schema","dispatch","save!","first_or_initialize","find_by","associations"] do
    throw (IO.userError "not baseline")
  unless Pick.check k.prior && Keys.check k.prior k.keys p.prior && Pairs.check p prior &&
      Pairs.noSchema k p && Actions.check prior b.plans baseline do throw (IO.userError "prior")
  unless !b.withdrawn.available.contains "schema" && Actions.check p.withdrawn b.plans b.withdrawn &&
    decide (b.withdrawn.actual = k.prior.base.actual) do throw (IO.userError "rollback")
  let replay := fun (arm : Keys.Arm) =>
    arm.available == ["dispatch","stringCache","html_safe","write"] &&
    Graphs.check b.withdrawn f arm
  let some top := f.arms.head? | throw (IO.userError "missing graph")
  return (f, f.arms.map (Graphs.check baseline f) ++
    [Graphs.check baseline { f with reads := f.reads.drop 1 } top,
     Graphs.check baseline { f with blockType := "::Array[::String]" } top,
     Graphs.check baseline { f with writers := f.writers.map (fun w => {w with options := ["integer"]}) } top,
     replay f.withdrawn, replay { f.withdrawn with actual := top.actual },
     f.schemaOnly.available == top.available && Graphs.check b.withdrawn f f.schemaOnly])

def main (args : List String) : IO Unit := do
  let (_,checks) ← Graphs.replay args
  IO.println (toJson checks).compress
