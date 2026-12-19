import Expanded

namespace Expanded.Seal
-- A deliberately narrow exact-source bridge. Changing the supported
-- grammar requires a new correspondence argument.
def source (selector : String) :=
  "class Token\n  def " ++ selector ++ " = 1\nend\n" ++
  "class Chain\n  def start(flag, other) = (if flag; carry(nil, false); else; carry(Token.new, true); end)\n" ++
  "  private\n  def visit(item) = carry(item, false)\n" ++
  "  def carry(payload, again)\n    visit(payload) if again\n    payload&." ++ selector ++ "\n  end\nend\n"

def signature (selector : String) :=
  "class Token\n  def " ++ selector ++ ": () -> untyped\nend\n" ++
  "class Chain\n  def start: (untyped, untyped) -> untyped\n" ++
  "  private def visit: (nil | ::Token) -> untyped\n" ++
  "  private def carry: (nil | ::Token, untyped) -> untyped\nend\n"

def check (before decl after edited : String) : Bool :=
  decide (before = source "stamp" ∧ decl = signature "stamp" ∧
    after = source "mark" ∧ edited = signature "mark")

-- An explicit obligation for each Ruby realization of the template.
-- The checker only binds bytes and the abstract body semantics.
def Corresponds (run : String → String → Observer.Tag → Result → Prop)
    (selector : String) : Prop :=
  ∀ v r, run (source selector) (signature selector) v r ↔ Returns true v .visit r

theorem transfer {before decl after edited : String}
    (ok : check before decl after edited = true)
    {run : String → String → Observer.Tag → Result → Prop}
    (pre : Corresponds run "stamp") (post : Corresponds run "mark")
    (v : Observer.Tag) (arg : v = .nilValue ∨ v = .token) :
    run before decl v (expected v) ∧ run after edited v (expected v) ∧
    ∀ r, run before decl v r ↔ run after edited v r := by
  obtain ⟨rfl,rfl,rfl,rfl⟩ := of_decide_eq_true ok
  have h := (nullableVisit v arg).1
  exact ⟨(pre v _).mpr h, (post v _).mpr h, fun r => (pre v r).trans (post v r).symm⟩

-- A changed visit can reject nil while agreeing on every original input.
def changed (v : Observer.Tag) (r : Result) := v = .token ∧ Returns true v .visit r

theorem insufficient :
    (∀ v, GuardedProjection.input Boundary.bypass .visit v →
      ∀ r, changed v r ↔ Returns true v .visit r) ∧
    Returns true .nilValue .visit .nilValue ∧ ¬ changed .nilValue .nilValue := by
  refine ⟨?_, .visit (.leaf (.skip rfl)), fun h => by cases h.1⟩
  intro v h r
  rcases (GuardedProjection.visit_iff Boundary.bypass _).mp h with ⟨eq,_⟩ | ⟨_,bad⟩
  · exact ⟨fun c => c.2, fun x => ⟨eq,x⟩⟩
  · cases bad

#print axioms transfer
#print axioms insufficient
end Expanded.Seal
