import TagControl
open TagControl TagBuffer
namespace TagCaller

-- This sublanguage admits only Integer literals after break.
inductive Returned where
  | rendered (value : Value)
  | escaped (n : Int)

inductive Call (a : Body) : Returned → Prop where
  | render : Eval a .done → Finish true input v → Call a (.rendered v)
  | jump : Eval a .jump → Call a (.escaped n)

def spelling : Bool → Bool → Option String
  | true,true => some "(::ActiveSupport::SafeBuffer | ::Integer)"
  | true,false => some "::ActiveSupport::SafeBuffer"
  | false,true => some "::Integer"
  | false,false => none

def inferCall (a : Body) : Option String :=
  if supported a then spelling ((exits a).contains .done) ((exits a).contains .jump)
  else none

def accepts : String → Returned → Prop
  | t,.rendered v =>
    (t = "::ActiveSupport::SafeBuffer" ∨ t = "(::ActiveSupport::SafeBuffer | ::Integer)") ∧
    ∃ s, v = .safe s
  | t,.escaped _ => t = "::Integer" ∨ t = "(::ActiveSupport::SafeBuffer | ::Integer)"

theorem checked (ok : check l = true) (found : inferCall a = some t)
    (exec : Call a v) : accepts t v := by
  unfold inferCall at found
  split at found
  · cases exec with
    | render e f =>
      have value := (normal ok f).2
      by_cases h : Exit.jump ∈ exits a <;>
        simp [sound e,h,spelling] at found <;> subst t <;> simp [accepts,value]
    | jump e =>
      by_cases h : Exit.done ∈ exits a <;>
        simp [sound e,h,spelling] at found <;> subst t <;> simp [accepts]
  · contradiction

theorem inhabited (found : inferCall a = some t) :
    Eval a .done ∨ Eval a .jump := by
  by_cases d : Exit.done ∈ exits a
  · exact Or.inl (complete a d)
  by_cases j : Exit.jump ∈ exits a
  · exact Or.inr (complete a j)
  simp [inferCall,d,j,spelling] at found

#print axioms checked
#print axioms inhabited
end TagCaller
open TagCaller
def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Body))
  let mut text := "class ::ProbeCalls\n"
  for (body,i) in rows.zipIdx do
    if let some t := inferCall body then
      text := text ++ s!"  def probe_{i}: () -> {t}\n"
  IO.FS.writeFile (args.drop 1).head! (text ++ "end\n")
