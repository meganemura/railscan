/-!
Shadow sites of a plain project.

A typed method keeps its type only when no code that runs can replace its
definition. A site is a place in the text that can (re)define a method: a
literal `define_method(:label)`, `alias_method :label, :other`, or one whose
name the text does not spell (`send(name, ...)`, `method(:define_method)`,
`instance_method(:define_method).bind_call`, a `Module.new` block that is
prepended). A site with a literal name can replace only that name; a site
with a computed name (`star`) can replace any.

`kept` proves that a method outside `shadowed` keeps its definition through
any run of the sites, in any order and any number of times. `starNeeded`
shows that leaving out the computed-name sites is unsound.
-/

namespace Shadows

inductive Site where
  | literal (name : String)
  | star
  deriving DecidableEq

/-- What a site can name when it runs. -/
def Names : Site → String → Prop
  | .literal n, m => m = n
  | .star, _ => True

/-- One run of a site: it installs `value` at a name it can reach. -/
structure Event (V : Type) where
  site : Site
  name : String
  value : V
  reach : Names site name

def install {V : Type} (table : String → V) (n : String) (v : V) : String → V :=
  fun m => if m = n then v else table m

def runAll {V : Type} (table : String → V) : List (Event V) → String → V
  | [] => table
  | e :: es => runAll (install table e.name e.value) es

/-- The names the rule leaves untyped. -/
def shadowed (sites : List Site) (m : String) : Bool :=
  sites.contains .star || sites.contains (.literal m)

theorem kept {V : Type} (sites : List Site) (m : String)
    (free : shadowed sites m = false) :
    ∀ (es : List (Event V)) (table : String → V),
      (∀ e ∈ es, e.site ∈ sites) → runAll table es m = table m := by
  intro es
  induction es with
  | nil => intro table _; rfl
  | cons e es ih =>
    intro table from_sites
    simp only [runAll]
    rw [ih _ (fun e' mem => from_sites e' (List.mem_cons_of_mem _ mem))]
    simp only [install]
    have mem := from_sites e (List.mem_cons_self ..)
    have ne : m ≠ e.name := by
      intro eq
      have reach := e.reach
      cases hs : e.site with
      | star =>
        rw [hs] at mem
        simp [shadowed, mem] at free
      | literal n =>
        rw [hs] at reach mem
        simp only [Names] at reach
        subst eq
        rw [reach] at free
        simp [shadowed, mem] at free
    simp [ne]

/-- Without the computed-name sites, a method the rule calls free is
replaced: `send(name, :label) { 42 }` with `name = :define_method`. -/
theorem starNeeded :
    let literalOnly (sites : List Site) (m : String) : Bool := sites.contains (.literal m)
    let e : Event Nat := ⟨.star, "label", 42, trivial⟩
    literalOnly [.star] "label" = false ∧
      runAll (fun _ => (0 : Nat)) [e] "label" ≠ (fun _ => (0 : Nat)) "label" := by
  decide

end Shadows

#print axioms Shadows.kept
#print axioms Shadows.starNeeded
