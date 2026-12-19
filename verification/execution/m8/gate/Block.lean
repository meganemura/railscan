import Body
open Body
namespace Block
abbrev Out := Except Body.Exit V

-- Forwarders preserve a nonlocal exit. Only the originating send catches it.
def forward (tail : V) : Out → Out
  | .ok _ => .ok tail
  | .error e => .error e

def origin : Out → Out
  | .error (.brk v) => .ok v
  | other => other

def invoke : Out → Out
  | .error (.next v) => .ok v
  | other => other

def chain (tails : List V) (v : Out) := tails.foldl (fun a t => forward t a) v

theorem escape (tails : List V) (x : V) :
    chain tails (.error (.brk x)) = .error (.brk x) := by
  induction tails with
  | nil => rfl
  | cons h t ih => exact ih

theorem carried (tails : List V) (x : V) :
    origin (chain tails (invoke (.error (.brk x)))) = .ok x := by
  change origin (chain tails (.error (.brk x))) = _
  rw [escape]
  rfl

theorem normalNext (x tail : V) :
    origin (forward tail (invoke (.error (.next x)))) = .ok tail := rfl

-- Constant body outcome on every iteration, standard Array dispatch.
def each (arr : List V) (body : Out) : Out :=
  match arr with
  | [] => .ok (.array [])
  | _ :: _ => origin (forward (.array arr) (invoke body))

theorem firstBreak (x head : V) (rest : List V) :
    each (head :: rest) (.error (.brk x)) = .ok x := rfl

theorem bareMiss (v : V) : each [v] (.error (.brk .null)) ≠ .ok (.array [v]) := by
  intro h
  cases h

#print axioms escape
#print axioms carried
#print axioms normalNext
#print axioms firstBreak
#print axioms bareMiss
end Block
