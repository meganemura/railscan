import Rename

namespace Flow.Missing

-- The hit identifier assumes name-insensitive behaviour of the method.
-- A missing send exposes at least the attempted name, even when both
-- lookups produce none. Ordinary NoMethodError only, no custom fallback.
inductive Observation where
  | hit (id : Nat)
  | miss (name : String)
  deriving DecidableEq

def observe (selector : String) : Option Nat → Observation
  | none => .miss selector
  | some id => .hit id

def prior (s : Site) := observe s.name (old s)
def later (dest : String) (s : Site) :=
  observe (if s.edited then dest else s.name) (new dest s)

theorem preserved {target src dest s} (good : Good target src dest s) :
    prior s = later dest s := by
  unfold prior later
  rw [← good.1]
  cases e : s.edited with
  | false => rfl
  | true => rw [good.2.1.mp e]; rfl

theorem allSites {n id src dest} {sites : Fin n → Site}
    (edits : Safe id src dest sites) (events : List (Fin n)) :
    events.map (fun i => prior (sites i)) = events.map (fun i => later dest (sites i)) := by
  induction events with
  | nil => rfl
  | cons i _ ih => simp only [List.map_cons,ih,preserved (edits.2.2 i)]

theorem missChanged {s : Site} {dest : String} (edited : s.edited = true)
    (ne : s.name ≠ dest) (miss : old s = none) (still : new dest s = none) :
    prior s ≠ later dest s := by
  simp [prior,later,observe,edited,miss,still,ne]

def nilSite : Site := ⟨[],[],"stamp",true⟩
example : old nilSite = new "mark" nilSite ∧ prior nilSite ≠ later "mark" nilSite ∧
    ¬Good 0 "stamp" "mark" nilSite := by decide +kernel

#print axioms allSites
#print axioms missChanged
end Flow.Missing
