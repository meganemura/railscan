import LoopExit
import Lean.Data.Json
namespace LoopRead

structure Row where
  name : String
  tokens : List String
  literals : List String
  element : String
  terminal : String
  output : String
  deriving Lean.FromJson

def arrayOf (e : String) := "::Array[" ++ e ++ "]"

def check (r : Row) :=
  !r.literals.isEmpty && ["::Integer","::String","bool"].contains r.element &&
  r.literals.all (· == r.element) && r.terminal == arrayOf r.element &&
  r.output == r.terminal

-- The names denote independently decoded types in a fixed environment.
theorem readback {E V : Type} (admits : String → V → Prop)
    {result : V} (xs : List E) (r : Row) (accepted : check r = true)
    (typed : admits r.terminal result) :
    ∀ v ys, LoopExit.Normal (LoopExit.drain result) xs v ys → admits r.output v := by
  have eq : r.output = r.terminal := eq_of_beq (Bool.and_eq_true _ _ |>.mp accepted).2
  rw [eq]
  exact (LoopExit.resultBound xs result _).mpr typed

-- Abstract array values by their element tags. Array#each returns self
-- at exhaustion, so the terminal vector is the original literal vector.
def denotes (name : String) (xs : List String) : Prop :=
  ∃ e, name = arrayOf e ∧ ∀ x ∈ xs, x = e

theorem literalResult (r : Row) (accepted : check r = true) :
    ∀ v ys, LoopExit.Normal (LoopExit.drain r.literals) r.literals v ys →
      denotes r.output v := by
  apply readback denotes r.literals r accepted
  simp only [check, Bool.and_eq_true] at accepted
  refine ⟨r.element, eq_of_beq accepted.1.2, ?_⟩
  intro x mem
  exact eq_of_beq (List.all_eq_true.mp accepted.1.1.2 x mem)

#print axioms literalResult
#print axioms readback
end LoopRead

namespace LoopRead
def letters (s : String) := !s.isEmpty && s.toList.all (fun c => 'a' ≤ c && c ≤ 'z')

def classify (s : String) : String :=
  if s == "true" || s == "false" then "bool"
  else if s.toNat?.any (fun n => toString n == s) then "::Integer"
  else if s.startsWith "\"" && s.endsWith "\"" &&
    letters ((s.drop 1).dropEnd 1).toString then "::String"
  else ""

def methodText (r : Row) :=
  "  def self." ++ r.name ++ "\n    e = [" ++ String.intercalate ", " r.tokens ++
  "].each\n    Kernel.loop { e.next }\n  end\n"

def source (rs : List Row) :=
  "class Drain\n" ++ String.join (rs.map methodText) ++ "end\n"

def signature (rs : List Row) :=
  "class ::Drain\n" ++ String.join (rs.map (fun r =>
    "  def self." ++ r.name ++ ": () -> " ++ r.output ++ "\n")) ++ "end\n"

def verify (src sig : String) (rs : List Row) :=
  src == source rs && sig == signature rs && !(rs.isEmpty) && (rs.map Row.name).Nodup &&
  rs.all (fun r => letters r.name && r.tokens.map classify == r.literals && check r)

theorem linked (ok : verify src sig rs = true) (member : r ∈ rs) :
    src = source rs ∧ sig = signature rs ∧ ∀ v ys, LoopExit.Normal
      (LoopExit.drain (r.tokens.map classify)) (r.tokens.map classify) v ys → denotes r.output v := by
  simp only [verify, Bool.and_eq_true] at ok
  have row := List.all_eq_true.mp ok.2 r member
  simp only [Bool.and_eq_true] at row
  have eq : r.tokens.map classify = r.literals := eq_of_beq row.1.2
  rw [eq]
  exact ⟨eq_of_beq ok.1.1.1.1,eq_of_beq ok.1.1.1.2,literalResult r row.2⟩
#print axioms linked
end LoopRead

def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!))
  let rows : List LoopRead.Row ← IO.ofExcept (Lean.fromJson? json)
  let src ← IO.FS.readFile args[1]!
  let sig ← IO.FS.readFile args[2]!
  IO.println (Lean.toJson (LoopRead.verify src sig rows,rows.map LoopRead.check)).compress
