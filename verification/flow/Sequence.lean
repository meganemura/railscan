import Reach
import Inventory
namespace Sequence

abbrev Program := List (Nat × List Nat)
def start (i : Nat) := 2*i
def done (i : Nat) := 2*i+1

-- Each frame has a sequence of selected children. The prior list
-- contains caller entry followed by earlier normal returns, in order.
def emit (i : Nat) (prior : List Nat) : List Nat → List Flow.Rule
  | [] => [(done i, prior)]
  | j :: js => (start j, prior) :: emit i (prior ++ [done j]) js

def compile (roots : List Nat) (prog : Program) :=
  roots.map (fun i => (start i, [])) ++
    prog.flatMap (fun (i,js) => emit i [start i] js)

-- A trace can enter a frame without ever returning from it.
inductive Event (roots : List Nat) (prog : Program) : Nat → Prop where
  | root : i ∈ roots → Event roots prog (start i)
  | call : (i, pre ++ j :: post) ∈ prog → Event roots prog (start i) →
      (∀ k ∈ pre, Event roots prog (done k)) → Event roots prog (start j)
  | ret : (i, js) ∈ prog → Event roots prog (start i) →
      (∀ k ∈ js, Event roots prog (done k)) → Event roots prog (done i)

theorem prefixRule (i : Nat) (pre post prior : List Nat) :
    (match post with
    | [] => done i
    | j :: _ => start j, prior ++ pre.map done) ∈ emit i prior (pre ++ post) := by
  induction pre generalizing prior with
  | nil => cases post <;> simp [emit]
  | cons j js ih =>
    have h := ih (prior ++ [done j])
    simp only [List.append_assoc, List.singleton_append] at h
    exact List.mem_cons_of_mem _ h

theorem rule {roots : List Nat} {prog : Program} {i pre post}
    (body : (i, pre ++ post) ∈ prog)
    (entry : Flow.Derive (compile roots prog) (start i))
    (earlier : ∀ k ∈ pre, Flow.Derive (compile roots prog) (done k)) :
    Flow.Derive (compile roots prog) (match post with
      | [] => done i
      | j :: _ => start j) := by
  apply Flow.Derive.step (_, [start i] ++ pre.map done)
  · exact List.mem_append_right _ (List.mem_flatMap.mpr ⟨_, body, prefixRule i pre post _⟩)
  · intro x hx
    rcases List.mem_cons.mp hx with h | h
    · exact h.symm ▸ entry
    · obtain ⟨k, hk, rfl⟩ := List.mem_map.mp h
      exact earlier k hk

theorem sound {roots prog p x} (ok : Flow.check (compile roots prog) p = true)
    (h : Event roots prog x) : Flow.has p x = true := by
  apply (Flow.exact _ _ ok _).mpr
  induction h with
  | root h =>
    apply Flow.Derive.step (_, [])
    · exact List.mem_append_left _ (List.mem_map.mpr ⟨_, h, rfl⟩)
    · intro _ m; cases m
  | call h _ _ entered prev => exact rule h entered prev
  | @ret i js h _ _ entered prev =>
    exact rule (pre := js) (post := []) (by simpa using h) entered prev

end Sequence

namespace Sequence

-- Test the particular send, never just the callee's entry bit.
def fires (p : Flow.Proof) (i : Nat) (pre : List Nat) :=
  Flow.has p (start i) && pre.all (fun j => Flow.has p (done j))

theorem reachesSend {roots prog p i pre}
    (ok : Flow.check (compile roots prog) p = true)
    (entered : Event roots prog (start i))
    (prior : ∀ j ∈ pre, Event roots prog (done j)) :
    fires p i pre = true :=
  Bool.and_eq_true_iff.mpr ⟨sound ok entered, List.all_eq_true.mpr fun j h => sound ok (prior j h)⟩

open Permit Inventory

-- Every actual send must be mapped to the matching frame and prefix.
-- The compiler consumes the independent program, not the proposed edges.
structure Link where
  frame : Nat
  previous : List Nat

def mapped (w : World V) (inputs : List Origin) (roots : List Nat) (prog : Program)
    (loc : Origin → Link) : Prop :=
  ∀ o ∈ inputs, ∀ x y, w.send o.path x y →
    Event roots prog (start (loc o).frame) ∧
    ∀ j ∈ (loc o).previous, Event roots prog (done j)

theorem deadSound {w : World V} {inputs roots prog loc p}
    (ok : Flow.check (compile roots prog) p = true)
    (maps : mapped w inputs roots prog loc)
    (dead : ∀ o ∈ inputs, o.reach = .dead →
      fires p (loc o).frame (loc o).previous = false) : DeadSound w inputs := by
  intro o ho hd x y sent
  obtain ⟨e, r⟩ := maps o ho x y sent
  exact Bool.noConfusion ((dead o ho hd).symm.trans (reachesSend ok e r))

theorem application {w : World V} {owner caller inputs listed rows rbs roots prog loc p}
    (cert : Flow.check (compile roots prog) p = true)
    (maps : mapped w inputs roots prog loc)
    (dead : ∀ o ∈ inputs, o.reach = .dead →
      fires p (loc o).frame (loc o).previous = false)
    (ok : Inventory.check owner caller inputs listed rows rbs = true)
    (all : Complete w (demand owner caller inputs) inputs)
    (facts : Facts w (rows.map Evidence.facts)) (runs : State.Traces w) (api : RailsPermit w) :
    declaration (demand owner caller inputs) = rbs ∧
    ∀ y, w.returns (demand owner caller inputs) y → w.parameters y :=
  derive ok all (deadSound cert maps dead) facts runs api

-- Frame 2 is independently entered. The call from 0 to 2 cannot
-- execute because 1 recurses forever. The callee bit alone is wrong.
def loop : Program := [(0,[1,2]), (1,[1]), (2,[])]
def ranks : Flow.Proof := [(0,0),(4,0),(2,1),(5,1)]
theorem certified : Flow.check (compile [0,2] loop) ranks = true := by decide +kernel
example : Flow.has ranks (start 2) = true := by decide +kernel
example : fires ranks 0 [1] = false := by decide +kernel
example : ¬ Event [0,2] loop (done 1) := by
  intro h
  have absent : Flow.has ranks (done 1) = false := by decide +kernel
  exact Bool.noConfusion (absent.symm.trans (sound certified h))
example : Flow.check (compile [0,2] loop) ((3,2) :: ranks) = false := by decide +kernel

-- A terminating predecessor enables that same send.
def stops : Program := [(0,[1,2]), (1,[]), (2,[])]
def more : Flow.Proof := (3,2) :: (1,3) :: ranks
example : Flow.check (compile [0,2] stops) more = true := by decide +kernel
example : fires more 0 [1] = true := by decide +kernel

#print axioms sound
#print axioms application
end Sequence

namespace Sequence

theorem decodeRule {i prior js r} (h : r ∈ emit i prior js) :
    ∃ pre post, js = pre ++ post ∧ r.2 = prior ++ pre.map done ∧
      r.1 = match post with | [] => done i | j :: _ => start j := by
  induction js generalizing prior with
  | nil =>
    obtain rfl := List.mem_singleton.mp h
    exact ⟨[], [], rfl, (List.append_nil _).symm, rfl⟩
  | cons j js ih =>
    rcases List.mem_cons.mp h with eq | later
    · subst r; exact ⟨[], j :: js, rfl, (List.append_nil _).symm, rfl⟩
    · obtain ⟨pre, post, eq, deps, head⟩ := ih later
      refine ⟨j :: pre, post, congrArg (List.cons j) eq, ?_, head⟩
      simpa using deps

theorem complete {roots prog p x} (ok : Flow.check (compile roots prog) p = true)
    (yes : Flow.has p x = true) : Event roots prog x := by
  have h := (Flow.exact _ _ ok _).mp yes
  clear yes
  induction h with
  | step r rule _ ih =>
    rcases List.mem_append.mp rule with entry | body
    · obtain ⟨i, hi, rfl⟩ := List.mem_map.mp entry
      exact .root hi
    · obtain ⟨⟨i,js⟩, hbody, method⟩ := List.mem_flatMap.mp body
      obtain ⟨pre, post, rfl, deps, head⟩ := decodeRule method
      have entered := ih (start i) (by rw [deps]; simp)
      have prev : ∀ k ∈ pre, Event roots prog (done k) := by
        intro k hk
        apply ih
        rw [deps]
        exact List.mem_append_right _ (List.mem_map.mpr ⟨_, hk, rfl⟩)
      rw [head]
      cases post with
      | nil => exact .ret (by simpa using hbody) entered prev
      | cons j js => exact .call hbody entered prev

#print axioms complete
end Sequence

namespace Sequence
open Permit Inventory

def verifyDead (inputs : List Origin) (loc : Origin → Link) (p : Flow.Proof) :=
  inputs.all fun o => decide (o.reach = .dead → fires p (loc o).frame (loc o).previous = false)

def accept (owner caller : String) (inputs listed : List Origin)
    (rows : List Evidence) (rbs : String) (roots : List Nat) (prog : Program)
    (loc : Origin → Link) (p : Flow.Proof) :=
  Flow.check (compile roots prog) p && verifyDead inputs loc p &&
  Inventory.check owner caller inputs listed rows rbs

theorem conditional {w : World V} {owner caller inputs listed rows rbs roots prog loc p}
    (ok : accept owner caller inputs listed rows rbs roots prog loc p = true)
    (maps : mapped w inputs roots prog loc)
    (all : Complete w (demand owner caller inputs) inputs)
    (facts : Facts w (rows.map Evidence.facts)) (runs : State.Traces w) (api : RailsPermit w) :
    declaration (demand owner caller inputs) = rbs ∧
    ∀ y, w.returns (demand owner caller inputs) y → w.parameters y := by
  obtain ⟨pre, wire⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨cert, dead⟩ := Bool.and_eq_true_iff.mp pre
  exact application cert maps (fun o h => of_decide_eq_true (List.all_eq_true.mp dead o h))
    wire all facts runs api

-- Synthetic control only. A call in frame 0 follows frame 1. A separate
-- live send in frame 2 has no predecessors. Same inputs and labels.
private def base : Origin :=
  ⟨⟨"base", .literal⟩, "A", "B", (0,1), (2,3), (4,5), "fixture", .live⟩
private def child : Origin := {base with path := ⟨"child",.literal⟩, reach := .dead}
private def inputs := [base, child]
private def locations (o : Origin) : Link :=
  if o.path.site = "child" then ⟨0,[1]⟩ else ⟨2,[]⟩
private def evidence : List Evidence := [⟨base, ⟨"C", "m", base.path, required⟩⟩]
private def test (program : Program) (p : Flow.Proof) :=
  accept "C" "m" inputs inputs evidence "class C\n  def m: () -> ::ActionController::Parameters\nend\n"
    [0,2] program locations p

theorem blocked : test loop ranks = true := by decide +kernel
theorem returnsAgain : test stops more = false := by decide +kernel
theorem stale : test stops ranks = false := by decide +kernel

#print axioms conditional
end Sequence
