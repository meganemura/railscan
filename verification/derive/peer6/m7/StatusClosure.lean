import StatusExactCore
open GeneratedStatus StatusCaller StatusExact
namespace StatusClosure

structure Node where
  key : String
  result : String
  direct : Option Nat
  edges : List String
  deriving Lean.FromJson

def localOK (b : Bundle) (g : List Node) (keep : List String) (n : Node) :=
  match n.direct with
  | some i => n.edges.isEmpty && b.uses[i]?.any fun u =>
      linked b u && u.result == n.result
  | none => !n.edges.isEmpty && n.edges.all fun k =>
      keep.contains k && g.any fun child => child.key == k && child.result == n.result

def closed (b : Bundle) (g : List Node) (keep : List String) :=
  keep.all fun k => g.any fun n => n.key == k && localOK b g keep n

-- The same node is selected by identity even if the results coincide.
-- Intermediate calls may loop. Only finite returns have a derivation.
inductive Trace (b : Bundle) (g : List Node) : Node → Option Bool → Prop where
  | source {n : Node} {i u c x} :
      n.direct = some i → b.uses[i]? = some u → b.rows[u.index]? = some c →
      Exit c.rule u.ctx x → Trace b g n x
  | branch {n child : Node} {x} :
      n.direct = none → child.key ∈ n.edges → child ∈ g →
      Trace b g child x → Trace b g n x

def unique (g : List Node) :=
  g.all fun n => g.all fun m => n.key != m.key || decide (n.result = m.result ∧ n.direct = m.direct ∧ n.edges = m.edges)

theorem same {g : List Node} (h : unique g = true) {n m : Node}
    (hn : n ∈ g) (hm : m ∈ g) (e : n.key = m.key) : n = m := by
  have p := List.all_eq_true.mp (List.all_eq_true.mp h n hn) m hm
  cases n; cases m
  simp_all [unique]

private theorem both {a b : Bool} (h : (a && b) = true) : a = true ∧ b = true := by simpa using h

theorem sound {g : List Node} (u : unique g = true) (ok : closed b g keep = true)
    (run : Trace b g n x) (mem : n ∈ g) (live : n.key ∈ keep) :
    denotes n.result x := by
  have atNode : ∀ m ∈ g, m.key ∈ keep → localOK b g keep m = true := by
    intro m hm hk
    obtain ⟨z,hz,test⟩ := List.any_eq_true.mp (List.all_eq_true.mp ok m.key hk)
    have eq := same u hz hm (beq_iff_eq.mp (both test).1)
    subst z
    exact (both test).2
  induction run with
  | source hd hi hc path =>
    have h := atNode _ mem live
    simp only [localOK,hd,hi,Option.any_some,Bool.and_eq_true,beq_iff_eq] at h
    obtain ⟨_,c',hc',valid⟩ := atSite h.2.1
    rw [hc] at hc'
    cases hc'
    rw [← h.2.2]
    exact (valid _).mp path
  | @branch n child x hd edge member _ ih =>
    have h := atNode _ mem live
    simp only [localOK,hd,Bool.and_eq_true] at h
    have dep := both (List.all_eq_true.mp h.2 child.key edge)
    obtain ⟨z,hz,test⟩ := List.any_eq_true.mp dep.2
    have eq := same u hz member (beq_iff_eq.mp (both test).1)
    subst z
    rw [← beq_iff_eq.mp (both test).2]
    exact ih member (List.contains_iff_mem.mp dep.1)
#print axioms sound
end StatusClosure
open StatusClosure

def main (args : List String) : IO Unit := do
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Bundle))
  let g ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Node))
  let live := g.map Node.key
  let [fork] := g.filter (fun n => n.direct.isNone) | throw (IO.userError "fork count")
  unless g.length == 11 && live.eraseDups.length == 11 && fork.edges.eraseDups.length == 2 &&
      (g.filterMap Node.direct).mergeSort == List.range 10 && unique g && closed b g live do
    throw (IO.userError "status graph")
  for k in live do
    let cut := live.erase k
    unless closed b g cut == !fork.edges.contains k && closed b g (cut.erase fork.key) do
      throw (IO.userError "bad deletion")
  let counts := b.rows.zipIdx.map fun (c,i) =>
    let reduced := {b with rows := b.rows.set i {c with active := []}}
    let kept := g.filter (fun n => localOK reduced g live n) |>.map Node.key
    let final := if closed reduced g kept then kept else kept.erase fork.key
    (closed reduced g final,live.length-final.length)
  unless counts.all Prod.fst do throw (IO.userError "incomplete withdrawal")
  IO.println (counts.map Prod.snd |>.filter (· > 0))
