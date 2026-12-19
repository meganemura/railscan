namespace NamespaceCache
inductive Choice where
  | html4 | html5

def select (available : Bool) := if available then Choice.html5 else .html4

-- Definedness, not truthiness: a pre-existing nil is not a cache miss.
inductive Get (resolve : Choice → V) (available : Bool) : Option V → V → Option V → Prop where
  | hit : Get resolve available (some x) x (some x)
  | miss : Get resolve available none (resolve (select available)) (some (resolve (select available)))

def valid (p : V → Prop) (c : Option V) := ∀ v, c = some v → p v

theorem cached {resolve : Choice → V} {p : V → Prop}
    (alternatives : ∀ c, p (resolve c)) (inv : valid p before)
    (run : Get resolve available before v after) : p v ∧ valid p after := by
  cases run with
  | hit => exact ⟨inv _ rfl, inv⟩
  | miss =>
    refine ⟨alternatives _, ?_⟩
    intro x h
    cases h
    exact alternatives _

def spelling (c : Choice) (kind : String) :=
  "singleton(::Nokogiri::" ++ (match c with | .html4 => "HTML4" | .html5 => "HTML5") ++ "::" ++ kind ++ ")"

theorem classes (kind : String) (h : valid (fun x => x = spelling .html4 kind ∨ x = spelling .html5 kind) before)
    (run : Get (fun c => spelling c kind) available before v after) :
    v = spelling .html4 kind ∨ v = spelling .html5 kind :=
  (cached (fun c => by cases c <;> simp) h run).1

example : Get (fun _ => true) true (some false) false (some false) := .hit
#print axioms cached
#print axioms classes
end NamespaceCache
open NamespaceCache
def main : IO Unit := do
  for name in ["Document","DocumentFragment"] do
    IO.println ("(" ++ spelling .html4 name ++ " | " ++ spelling .html5 name ++ ")")
