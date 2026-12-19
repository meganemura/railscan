import HelperBindCore
namespace FormUse
open ViewYield

structure Use where
  helper : Option HelperBind.Packet
  standard : Bool
  stable : Bool
  owner : String
  name : String
  result : String
  deriving Lean.FromJson

def fields := ["button","text_area","radio_button","text_field","check_box",
  "submit","file_field","hidden_field","email_field","password_field"]

def binding (u : Use) : Bool :=
  match u.helper with
  | none => u.standard
  | some p => HelperBind.check p && p.caller.locals == [formClass]

def check (u : Use) :=
  binding u && u.stable && u.owner == formClass && u.result == "::String" &&
    (fields.contains u.name || u.name == "markdown_area")

-- The actual vector at entry, before any captured binding can change.
def Entry (u : Use) (xs : List String) : Prop :=
  match u.helper with
  | none => Emit ⟨.form,u.standard⟩ xs
  | some p => ∃ ctx real args, ctx ∈ p.lookup.contexts ∧
      HelperLookup.Realizes ctx real ∧
      (HelperLookup.first real = some p.owner →
       p.name = p.methodName → Emit p.yieldSite.path args) ∧
      BlockCaller.bind p.caller.params args = some xs

theorem receiver {u xs} (h : binding u = true) (e : Entry u xs) :
    xs = [formClass] := by
  unfold binding at h
  unfold Entry at e
  cases h₁ : u.helper with
  | none =>
    simp only [h₁] at h e
    rw [h] at e
    cases e
    rfl
  | some p =>
    simp only [h₁,Bool.and_eq_true,beq_iff_eq] at h e
    obtain ⟨ctx,real,args,inside,r,edge,bind⟩ := e
    have link := (HelperBind.chain h.1 inside r edge).2.2
    rw [bind] at link
    exact (Option.some.inj link).trans h.2

variable {State Value : Type}
theorem normal {u xs} (valid : check u = true) (entry : Entry u xs)
    (dispatch : State → String → String → Prop)
    (run : State → String → Value → State → Prop)
    (has : Value → String → Prop)
    (before after : State) (v : Value)
    (frame : xs = [formClass] → u.stable = true → dispatch before u.owner u.name)
    (rails : ∀ s n w t, n ∈ fields → dispatch s formClass n →
      run s n w t → has w "::String")
    (extension : ∀ s w t, dispatch s formClass "markdown_area" →
      run s "markdown_area" w t → has w "::String")
    (returned : run before u.name v after) : has v u.result := by
  simp only [check,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,List.contains_iff_mem] at valid
  obtain ⟨⟨⟨⟨b,stable⟩,owner⟩,ty⟩,method⟩ := valid
  have hit := frame (receiver b entry) stable
  rw [owner] at hit
  rw [ty]
  rcases method with m|m
  · exact rails _ _ _ _ m hit returned
  · rw [m] at hit returned
    exact extension _ _ _ hit returned

#print axioms normal
end FormUse
open Lean FormUse
def main (args : List String) : IO Unit := do
  let .ok uses := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Use)
    | throw (IO.userError "invalid uses")
  IO.println (toJson (uses.map check)).compress
