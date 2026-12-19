import VirtualWriterCore
namespace PermitInput
open ClosedInput VirtualWriter

-- The model tracks key and type, not the field payload.
def supported (p : Site) (x : Argument) :=
  (∃ t, ⟨x.key,t⟩ ∈ p.packet.evidence.decoded ∧ has x.atom t) ∨
  (p.enabled = true ∧ p.packet.evidence.owner = "::User" ∧
    x.key ∉ p.packet.evidence.protectedKeys ∧
    ∃ e ∈ p.entries, valid e = true ∧ e.key = x.key ∧ e.input = x.atom)

inductive Flow (keys : List String) (input : List Argument) : List Argument → Prop where
  | permit : (∀ a ∈ out, a ∈ input ∧ a.key ∈ keys) → Flow keys input out
  | merge : Flow keys input prev → Flow keys input
      (⟨"role",":administrator"⟩ :: prev.filter (fun a => a.key != "role"))

def fields := ["name","email_address","password"]
def expected (merge : Bool) :=
  (if merge then [Argument.mk "role" ":administrator"] else []) ++
  fields.map (fun k => Argument.mk k "::String")

inductive Route where
  | direct | firstRun | fixture
  deriving Lean.FromJson

structure Row where
  site : Site
  route : Route
  lhs : String
  returns : String
  deriving Lean.FromJson

def arguments : Route → List Argument
  | .direct => expected false
  | .firstRun => expected true
  | .fixture => [⟨"uid","::String"⟩]

def shape (args : List Argument) := args.map fun a => (a.key,a.atom)

def check (r : Row) :=
  VirtualWriter.accepts r.site && shape r.site.packet.args == shape (arguments r.route) &&
    match r.route with
    | .direct => r.site.packet.evidence.owner == "::User" && r.lhs == "::ActionController::Parameters" && r.returns == "::User"
    | .firstRun => r.site.packet.evidence.owner == "::User" && r.lhs == "::ActionController::Parameters" && r.returns == "::User & ::User::_Unsaved"
    | .fixture => r.site.packet.evidence.owner == "::Oauth::Client" && r.lhs == "::String" && r.returns == "::Oauth::Client & ::Oauth::Client::_Unsaved"

theorem covered {r : Row} (ok : check r = true) (m : a ∈ arguments r.route) :
    supported r.site a := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  have h : (a.key,a.atom) ∈ shape r.site.packet.args := by
    rw [ok.1.2]
    exact List.mem_map.mpr ⟨a,m,rfl⟩
  obtain ⟨⟨k,t⟩,inside,eq⟩ := List.mem_map.mp h
  cases a
  simp only [Prod.mk.injEq] at eq
  obtain ⟨rfl,rfl⟩ := eq
  exact partition ok.1.1 _ inside

theorem permitted {r : Row} (ok : check r = true)
    (route : r.route = .firstRun)
    (form : ∀ a ∈ input, a.key ∈ fields → a.atom = "::String")
    (run : Flow fields input out) : ∀ a ∈ out, supported r.site a := by
  induction run with
  | permit h =>
    intro a m
    obtain ⟨x,k⟩ := h a m
    apply covered ok
    rw [route]
    exact List.mem_cons_of_mem _ (List.mem_map.mpr ⟨a.key,k,by have z := form a x k; cases a; simp_all⟩)
  | merge _ ih =>
    intro a m
    rcases List.mem_cons.mp m with eq|m
    · apply covered ok
      rw [route,eq]
      exact List.mem_cons_self
    · exact ih _ (List.mem_filter.mp m).1

#print axioms permitted
theorem direct {r : Row} (ok : check r = true) (route : r.route = .direct)
    (input out : List Argument)
    (form : ∀ a ∈ input, a.key ∈ fields → a.atom = "::String")
    (filter : ∀ a ∈ out, a ∈ input ∧ a.key ∈ fields) :
    ∀ a ∈ out, supported r.site a := by
  intro a m
  obtain ⟨x,k⟩ := filter a m
  apply covered ok
  rw [route]
  exact List.mem_map.mpr ⟨a.key,k,by have z := form a x k; cases a; simp_all⟩
#print axioms direct
end PermitInput
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List PermitInput.Row)
    | throw (IO.userError "invalid rows")
  IO.println (toJson (rows.map PermitInput.check)).compress
