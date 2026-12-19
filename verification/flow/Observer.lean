import Sequence
import Name
namespace Observer
open Sequence

inductive Tag where
  | token | nilValue | falseValue | external
  deriving DecidableEq

-- One occurrence per selected carry frame. The prefix is computed
-- independently of the claimed active/blocked status of its sink.
structure Occurrence where
  frame : Nat
  prior : List Nat
  value : Tag
  safeNav : Bool
  deriving DecidableEq

def skips (s : Occurrence) := s.safeNav && decide (s.value = Tag.nilValue)

def Sent (roots : List Nat) (prog : Program) (s : Occurrence) : Prop :=
  Event roots prog (start s.frame) ∧
  (∀ j ∈ s.prior, Event roots prog (done j)) ∧
  ¬ (s.safeNav = true ∧ s.value = Tag.nilValue)

def active (p : Flow.Proof) (s : Occurrence) :=
  fires p s.frame s.prior && !skips s

theorem exactSend {roots prog p} (ok : Flow.check (compile roots prog) p = true)
    (s : Occurrence) : active p s = true ↔ Sent roots prog s := by
  have nav : (!skips s) = true ↔ ¬ (s.safeNav = true ∧ s.value = Tag.nilValue) := by
    unfold skips; cases s.safeNav <;> simp
  constructor
  · intro h
    obtain ⟨prior, guard⟩ := Bool.and_eq_true_iff.mp h
    obtain ⟨enter, prev⟩ := Bool.and_eq_true_iff.mp prior
    exact ⟨complete ok enter, fun j hj => complete ok (List.all_eq_true.mp prev j hj), nav.mp guard⟩
  · rintro ⟨enter, prev, guard⟩
    exact Bool.and_eq_true_iff.mpr ⟨reachesSend ok enter prev, nav.mpr guard⟩

inductive Verdict where
  | tokenOnly | noSend | foreign
  deriving DecidableEq

def classify (p : Flow.Proof) (sites : List Occurrence) : Verdict :=
  let live := sites.filter (active p)
  if live.isEmpty then .noSend
  else if live.all (fun s => decide (s.value = Tag.token)) then .tokenOnly
  else .foreign

def Eligible (roots : List Nat) (prog : Program) (sites : List Occurrence) :=
  (∃ s ∈ sites, Sent roots prog s) ∧
  ∀ s ∈ sites, Sent roots prog s → s.value = Tag.token

theorem exactVerdict {roots prog p} (ok : Flow.check (compile roots prog) p = true)
    (sites : List Occurrence) : classify p sites = .tokenOnly ↔ Eligible roots prog sites := by
  have mem (s : Occurrence) :
      s ∈ sites.filter (active p) ↔ s ∈ sites ∧ Sent roots prog s := by
    rw [List.mem_filter, exactSend ok]
  unfold classify
  dsimp only
  constructor
  · intro h
    split at h
    · contradiction
    · rename_i ne
      split at h
      · rename_i all
        obtain ⟨s, hs⟩ := List.exists_mem_of_ne_nil _ (by
          intro empty
          rw [empty] at ne
          exact ne rfl : sites.filter (active p) ≠ [])
        exact ⟨⟨s,(mem s).mp hs⟩, fun t ht sent =>
          of_decide_eq_true (List.all_eq_true.mp all t ((mem t).mpr ⟨ht,sent⟩))⟩
      · contradiction
  · rintro ⟨⟨s,hs,sent⟩, all⟩
    have h := (mem s).mpr ⟨hs,sent⟩
    split
    · rename_i empty
      simp at empty
      have bad := empty s hs
      have yes := (exactSend ok s).mpr sent
      rw [bad] at yes
      cases yes
    · apply ite_eq_left
      apply List.all_eq_true.mpr
      intro t ht
      obtain ⟨inside,called⟩ := (mem t).mp ht
      exact decide_eq_true (all t inside called)

#print axioms exactSend
#print axioms exactVerdict
end Observer

namespace Observer
open Sequence

def accept (roots : List Nat) (prog : Program) (p : Flow.Proof)
    (required proposed : List Occurrence) :=
  Flow.check (compile roots prog) p && decide (required = proposed) &&
  decide (classify p proposed = Verdict.tokenOnly)

theorem stamp {roots prog p required proposed n target src dest}
    {sites : Fin n → Flow.Site} (loc : Occurrence → Fin n)
    (ok : accept roots prog p required proposed = true)
    (edit : Flow.Safe target src dest sites)
    (bind : ∀ s ∈ required, s.value = Tag.token → (sites (loc s)).edited = true)
    (s : Occurrence) (inside : s ∈ required) (sent : Sent roots prog s)
    (body : Flow.Name.Expr) (guard : Option Bool) (flag : Bool) (arg : String)
    (known : guard = none ∨ guard = some flag)
    (stable : Flow.Name.stable guard body = true) :
    Flow.old (sites (loc s)) = some target ∧ Flow.new dest (sites (loc s)) = some target ∧
    Flow.Name.eval ⟨arg,flag,src,src⟩ body = Flow.Name.eval ⟨arg,flag,dest,dest⟩ body := by
  obtain ⟨pre, selected⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨valid, eq⟩ := Bool.and_eq_true_iff.mp pre
  have same := of_decide_eq_true eq
  subst proposed
  have token := ((exactVerdict valid _).mp (of_decide_eq_true selected)).2 s inside sent
  have lookup := edit.2.2 (loc s)
  have hit := lookup.2.1.mp (bind s inside token)
  exact ⟨hit,lookup.1.symm.trans hit,
    Flow.Name.preserved body guard ⟨arg,flag,src,src⟩ known stable dest dest⟩

-- Same receiver and same enclosing frame, distinct occurrence order.
-- Counting a reached target instead of the prefix would conflate these.
def early : Occurrence := ⟨0,[],.token,false⟩
def late : Occurrence := ⟨0,[1],.token,false⟩
example : active ranks early = true ∧ active ranks late = false := by decide +kernel
example : active more early = true ∧ active more late = true := by decide +kernel
example : accept [0,2] loop ranks [early,late] [early] = false := by decide +kernel
example : accept [0,2] loop ranks [early,late] [early,early] = false := by decide +kernel
example : accept [0,2] loop ranks [early,late] [late,early] = false := by decide +kernel

#print axioms stamp
end Observer
