import Interval

namespace Mutable.Interval
open Observer

-- The fixed prior_shop grammar. true denotes the local b. Its original
-- array remains accessible to registered methods even after rebinding.
structure Probe where
  size : Nat
  source : Bool
  dest : Bool
  guardB : Bool
  bindB : Bool
  threshold : Nat
  early : Bool
  readB : Bool
  deriving Repr

structure State where
  a : Nat
  b : Nat
  boundB : Bool

def inc (s : State) (b : Bool) : State :=
  if b then {s with b := s.b+1} else {s with a := s.a+1}

def sizeAt (s : State) (b : Bool) := if b then s.b else s.a

def pushIf (q : Probe) (s : State) :=
  if sizeAt s (q.guardB && s.boundB) = q.threshold then inc s (q.dest && s.boundB)
  else s

inductive Mode where
  | quiet | methodA | methodB | liveB | nestedB | refreshedB
  deriving Repr

def deliver (m : Mode) (s : State) :=
  match m with
  | .quiet => s
  | .methodA => inc s false
  | .methodB | .nestedB => inc s true
  | .liveB | .refreshedB => inc s s.boundB

def iteration (q : Probe) (m : Mode) (earlyFire : Bool) (s : State) :=
  let t := if q.early then s else pushIf q s
  let u := if earlyFire then deliver m t else t
  let v := {u with boundB := q.bindB}
  let w := if earlyFire then v else deliver m v
  if q.early then pushIf q w else w

-- Reserve one step for each subsequent read, as in 9f328f09.
def loop (q : Probe) (m : Mode) (t : Bool) (i : Nat) (s : State) :
    Nat → Option (Nat × Nat)
  | 0 => none
  | fuel+1 =>
    if i < sizeAt s q.source then
      loop q m t (i+1) (iteration q (if i = 0 then m else .quiet) t s) fuel
    else
      let b := q.readB && s.boundB
      let n := sizeAt s b
      if n ≤ fuel+1 then some (if b then 1 else q.size,n) else none

def run (q : Probe) (m : Mode) (earlyFire : Bool) :=
  loop q m earlyFire 0 ⟨q.size,1,true⟩ 20

def input (initial len width : Nat) : Path :=
  ⟨List.replicate initial .token, List.replicate (len-initial) (.push .outside),
    width,[.fresh true]⟩

-- A previously truncated baseline cannot be rescued by an injection.
def entry (q : Probe) (m : Mode) (t : Bool) (width : Nat) : Entry :=
  match run q .quiet true, run q m t with
  | some _, some (a,n) => .run (input a n width)
  | _,_ => .stop

def modes := [Mode.quiet,.methodA,.methodB,.liveB,.nestedB,.refreshedB]
def schedule := [true,false].flatMap fun t => modes.map fun m => (m,t)

def inventory (q : Probe) (width : Nat) :=
  schedule.map fun (m,t) => entry q m t width

-- A finite two-position contract is different from unknown multiplicity.
def required (q : Probe) (width : Nat) (closed : Bool) :=
  if closed then inventory q width else [.stop]

example : run ⟨1,false,false,false,false,2,true,false⟩ .liveB true = some (1,1) := by decide +kernel
example : run ⟨1,false,false,false,false,2,true,false⟩ .liveB false = some (1,3) := by decide +kernel

end Mutable.Interval

namespace Mutable.Interval

-- Test harness. The classifier consumes an untrusted snapshot pair for
-- each path. The observed lengths and decisions are differential controls.
abbrev Sample := Option (Nat × Nat × Evidence × Bool)
def verifySample (q : Probe) (m : Mode) (t : Bool) (width : Nat) (s : Sample) : Bool :=
  match run q m t, s with
  | none,none => true
  | some (a,n), some (a',n',e,expected) =>
    decide (a = a' ∧ n = n' ∧ a ≤ n) && valid (input a n width) e &&
      decide (accept (entry q m t width) e = expected)
  | _,_ => false

def empty : Snapshot := ⟨0,[],false,true⟩

def test (q : Probe) (width : Nat) (samples : List Sample) (expected : Bool) : Bool :=
  let req := inventory q width
  let rows := req.zip (samples.map fun s => match s with
    | none => (⟨empty,empty⟩ : Evidence)
    | some (_,_,e,_) => e)
  decide (samples.length = schedule.length) &&
    (schedule.zip samples).all (fun ((m,t),s) => verifySample q m t width s) &&
    decide (gate req rows = expected) && !gate req rows.tail &&
    !gate (required q width false) rows

-- An RHS push invalidates a previously saved length. A second receiver
-- with an already compatible suffix still permits partial replacement.
def saved : Path := ⟨[.token],[.push .outside],1,[.fresh true]⟩
def stale : Evidence := ⟨⟨1,[],true,false⟩,⟨1,[],true,false⟩⟩
def mixed : Evidence := ⟨⟨2,[(1,2)],true,false⟩,⟨2,[(1,2)],true,false⟩⟩
example : valid saved stale = false := by decide +kernel
example : valid saved mixed = true ∧ accept (.run saved) mixed = false := by decide +kernel
example : valid saved {mixed with post := ⟨2,[],true,false⟩} = false := by decide +kernel
example : accept (.run ⟨[.external,.token],[],1,[.fresh true]⟩)
    ⟨⟨2,[(0,1)],true,false⟩,⟨2,[],true,false⟩⟩ = true := by decide +kernel
example : gate [.stop] [(.stop,stale)] = false := by decide +kernel

end Mutable.Interval
