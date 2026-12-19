import Sequence
namespace Sequence.Order
open Permit Inventory

-- A selected frame ends at an API observation or contains that
-- observation between two normal child calls. The prefix is computed
-- from an independent ordered inventory, never from the rank producer.
structure Site where
  source : Origin
  frame : Nat
  index : Nat
  calls : List Nat

def link (s : Site) : Link := ⟨s.frame, s.calls.take s.index⟩

def agrees (prog : Program) (loc : Origin → Link) (s : Site) : Bool :=
  decide ((s.frame,s.calls) ∈ prog ∧ s.index ≤ s.calls.length ∧
    (loc s.source).frame = s.frame ∧ (loc s.source).previous = s.calls.take s.index)

def approved (owner caller : String) (sites : List Site) (listed : List Origin)
    (rows : List Evidence) (rbs : String) (roots : List Nat) (prog : Program)
    (loc : Origin → Link) (p : Flow.Proof) :=
  sites.all (agrees prog loc) &&
  accept owner caller (sites.map Site.source) listed rows rbs roots prog loc p

-- This external premise now mentions only the independent sites,
-- not the possibly malicious proposed prefix function.
def faithful (w : World V) (sites : List Site) (roots : List Nat) (prog : Program) :=
  ∀ s ∈ sites, ∀ x y, w.send s.source.path x y →
    Event roots prog (start s.frame) ∧
    ∀ j ∈ s.calls.take s.index, Event roots prog (done j)

theorem alignedLinks {w : World V} {sites roots prog loc}
    (ok : sites.all (agrees prog loc) = true)
    (truth : faithful w sites roots prog) :
    mapped w (sites.map Site.source) roots prog loc := by
  intro o ho x y sent
  obtain ⟨s, hs, rfl⟩ := List.mem_map.mp ho
  obtain ⟨_, _, frame, previous⟩ := of_decide_eq_true (List.all_eq_true.mp ok s hs)
  rw [frame, previous]
  exact truth s hs x y sent

theorem sound {w : World V} {owner caller sites listed rows rbs roots prog loc p}
    (ok : approved owner caller sites listed rows rbs roots prog loc p = true)
    (truth : faithful w sites roots prog)
    (all : Complete w (demand owner caller (sites.map Site.source)) (sites.map Site.source))
    (facts : Facts w (rows.map Evidence.facts)) (runs : State.Traces w) (api : RailsPermit w) :
    declaration (demand owner caller (sites.map Site.source)) = rbs ∧
    ∀ y, w.returns (demand owner caller (sites.map Site.source)) y → w.parameters y := by
  obtain ⟨alignment, cert⟩ := Bool.and_eq_true_iff.mp ok
  exact conditional cert (alignedLinks alignment truth) all facts runs api

-- Same frame and calls. Moving the send from before the nonreturning
-- call to after it changes reachability. The old gate cannot see this
-- without its mapped premise. The extra independent input can.
private def first : Origin :=
  ⟨⟨"base", .literal⟩, "A", "B", (0,1), (2,3), (4,5), "fixture", .live⟩
private def second : Origin := {first with path := ⟨"child", .literal⟩, reach := .dead}
private def rows : List Evidence := [⟨first, ⟨"C","m",first.path,required⟩⟩]
private def member := declaration (demand "C" "m" [first,second])
private def proposed (o : Origin) : Link :=
  if o.path.site = "child" then ⟨0,[1]⟩ else ⟨2,[]⟩
private def trial (idx : Nat) :=
  approved "C" "m" [⟨first,2,0,[]⟩, ⟨second,0,idx,[1,2]⟩]
    [first,second] rows member [0,2] loop proposed ranks

example : accept "C" "m" [first,second] [first,second] rows member [0,2] loop proposed ranks = true :=
  by decide +kernel
example : fires ranks 0 [] = true := by decide +kernel
example : trial 0 = false := by decide +kernel
example : trial 1 = true := by decide +kernel
example : trial 2 = false := by decide +kernel
example : trial 3 = false := by decide +kernel

#print axioms sound
end Sequence.Order
