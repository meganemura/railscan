import Exposure
import Pump
import Lift
import Late
import Width

open Mutable.Interval Mutable.Interval.Poll

def nodesFrom (xs : List Nat) (acc : List Node := []) : List Node :=
  match xs with
  | i::pc::b::a::l::rest => if b > 1 then [] else nodesFrom rest (⟨i,pc,b == 1,a,l⟩::acc)
  | [] => acc.reverse
  | _ => []

-- Independent mixed-radix decoding of the 1522 product and callbacks.
def requiredHeader (i : Nat) :=
  [i/576+1,i/288%2,i/144%2,i/72%2,i/36%2,i/12%3+1,1-i/6%2,i/3%2,i%3]

def checkLine (index : Nat) (line : String) : Option (String × Bool) :=
  match (line.trimAscii.toString.splitToList (· == ' ')).map (·.toNat!) with
  | a::src::dst::g::b::n::early::read::k::x::y::z::u::v::aa::ab::ba::bb::rest =>
    let q : Probe := ⟨a,src == 1,dst == 1,g == 1,b == 1,n,early == 1,read == 1⟩
    let states := nodesFrom rest
    let cases := [(false,false),(false,true),(true,false),(true,true)]
    let full := witness q k (root q) 81 && passes q none states
    let good := [a,src,dst,g,b,n,early,read,k] == requiredHeader index &&
      [x,y,z,u,v,aa,ab,ba,bb].all (· ≤ 1) &&
      ordered q k (seeded q) states && closed q k states &&
      (cases.map (fun (d,l) => full && resetPass q k d l states) ==
        [aa,ab,ba,bb].map (· == 1)) &&
      ([some 0,some 1,some 3,some 20,none].map (fun w => witness q k (root q) 81 && passes q w states) ==
        [x,y,z,u,v].map (· == 1))
    if !good then none
    else if !full then (if cutWitness q states then some ("cut", false) else none)
    else match minimum q states with
    | none => if unboundedAt q k states then some ("replace", separate q k states) else none
    | some w =>
      let ends := (states.filter (exit q)).map fun s =>
        let r := ref s q.readB
        s!"{initLen q r},{len s r}"
      if passes q (some w) states && (w == 0 || !passes q (some (w-1)) states) then
        some (s!"{w} {String.intercalate " " ends.eraseDups}", separate q k states)
      else none
  | _ => none

def main (args : List String) : IO Unit := do
  let stream ← IO.FS.Handle.mk args.head! .read
  let mut count := 0
  repeat
    let line ← stream.getLine
    if line.isEmpty then break
    match checkLine count line with
    | none => throw (IO.userError s!"bad graph {count}")
    | some (result,apart) =>
      IO.println result
      if apart then IO.eprintln s!"apart {count} {result}"
    count := count+1
  unless count == 1728 do throw (IO.userError s!"only {count} graphs")
  IO.eprintln s!"verified {count} graphs"
