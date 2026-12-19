import Lean.Data.Json
namespace Counters

def inc := "increment!"
def dec := "decrement!"
def prior := "(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped"
def projected := ["(::Symbol | ::String, ?::Integer) -> self",prior]

structure Body where
  name : String
  layer : String
  digest : String
  deriving Lean.FromJson, BEq

structure Link where
  host : String
  name : String
  layer : String
  ahead : List String
  provider : String
  actual : List String
  deriving Lean.FromJson

structure Row where
  owner : String
  name : String
  hosts : List String
  before : String
  after : List String
  deriving Lean.FromJson

structure Bundle where
  lock : String
  bodies : List Body
  links : List Link
  rows : List Row
  deriving Lean.FromJson

def cb : Body := ⟨inc,"Callbacks","6ec747481733305d80e526e5f1c82c222f5535712f5cc632e1a264e8c6ebd603"⟩
def de : Body := ⟨dec,"Persistence","741a9a0d56f44b0dae3deac48a55ae0dc9869cea5e5a44abf32e4936061cf6dd"⟩
def pe : Body := ⟨inc,"Persistence","f56468fddae08af5b5330fb1980b37c9b9b5f66cd25ad3cf34ca0998c99bfa57"⟩

def bound (d : Bundle) (h : String) (b : Body) :=
  d.bodies.contains b && d.links.any fun l => l.host == h && l.name == b.name &&
    l.layer == b.layer && l.ahead.isEmpty && l.actual == projected

def needs (d : Bundle) (h n : String) :=
  d.lock == "a5c41c6b5fa8b7ddff26b13dcf97bd2c77c9404bcd33c4229668477bde212712" &&
  d.bodies.contains pe && bound d h cb && (n == inc || (n == dec && bound d h de))

def checked (d : Bundle) (r : Row) :=
  r.before == prior && r.after == projected && !r.hosts.isEmpty &&
  r.hosts.all fun h => needs d h r.name && d.links.any fun l =>
    l.host == h && l.name == r.name && (r.owner.endsWith "::_Shared" || l.provider == r.owner)

-- Normal executions only. The state may include arbitrary heap effects.
-- Truthy touch permits a non-yielding callback with arbitrary result.
inductive Run (receiver : V) : String → Bool → S → S → V → Prop where
  | persist : Run receiver "persist" touch s t receiver
  | tap : Run receiver "persist" touch s u v → Run receiver "optimistic" touch s t v
  | direct : Run receiver "persist" false s t v → Run receiver inc false s t v
  | wrapped : Run receiver "optimistic" false s t v → Run receiver inc false s t v
  | callback : Run receiver inc true s t v
  | negate : Run receiver inc touch u t v → Run receiver dec touch s t v

theorem identityResult (run : Run receiver n false s t v) : v = receiver := by
  generalize eq : false = flag at run
  induction run with
  | persist => rfl
  | callback => contradiction
  | tap _ ih | negate _ ih => exact ih eq
  | direct _ ih | wrapped _ ih => exact ih rfl

example : Run true dec true () () false :=
  .negate (u := ()) .callback

theorem normal (ok : checked d r = true) (mem : h ∈ r.hosts)
    (actual : String → String → V → S → S → V → Prop)
    (bridge : needs d h r.name = true → ∀ x s t v, actual h r.name x s t v →
      Run x r.name false s t v)
    (exit : actual h r.name receiver s t v) :
    r.after = projected ∧ v = receiver := by
  simp only [checked,Bool.and_eq_true,beq_iff_eq] at ok
  have w := List.all_eq_true.mp ok.2 h mem
  exact ⟨ok.1.1.2,identityResult (bridge (Bool.and_eq_true_iff.mp w).1 _ _ _ _ exit)⟩

#print axioms normal
end Counters
open Counters

def main (args : List String) : IO Unit := do
  let d ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Bundle))
  let keys := d.links.map fun l => (l.host,l.name)
  unless d.links.length == 40 && keys.eraseDups.length == 40 && d.rows.length == 44 &&
      d.rows.all (checked d) && d.links.all (fun l => d.rows.any fun r =>
        r.owner == l.provider && r.name == l.name && r.hosts.contains l.host) do
    throw (IO.userError "coverage")
  for b in [pe,cb,de] do
    let revised := {d with bodies := d.bodies.filter (· != b)}
    for r in d.rows do
      if checked revised r != (b == de && r.name == inc) then throw (IO.userError "body cut")
  if d.rows.any (checked {d with lock := ""}) then throw (IO.userError "lock cut")
  let mut cuts := 0
  for l in d.links do
    let revised := {d with links := d.links.filter fun x => x.host != l.host || x.name != l.name}
    for r in d.rows do
      let expected := r.hosts.contains l.host && (l.name == inc || r.name == dec)
      if expected == checked revised r then throw (IO.userError "binding cut")
      if expected then cuts := cuts + 1
  IO.println (d.links.length,d.rows.length,cuts)
