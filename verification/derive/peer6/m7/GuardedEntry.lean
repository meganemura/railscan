import LinkedCore
open Saturation EntryJoin LinkedEntry
namespace GuardedEntry
structure Evidence where
  slot : Nat
  groups : List Nat
  cert : Cert
  deriving Lean.FromJson

def link (e : Evidence) : Link := ⟨e.slot :: e.groups,e.cert⟩

def accept (rules : List Rule) (xs : Trace) (live : List String) (e : Evidence) :=
  validate rules xs && !e.groups.isEmpty && passes xs live (link e)

theorem grounded (h : accept rules xs live e = true)
    (closed : Closed rules P) :
    P e.slot ∧ (∀ g ∈ e.groups, P g) ∧ check live e.cert = true := by
  obtain ⟨h,pass⟩ := Bool.and_eq_true_iff.mp h
  obtain ⟨all,cert⟩ := (valid (Bool.and_eq_true_iff.mp h).1).mp pass
  exact ⟨all _ (by simp [link]) P closed,
    fun g hg => all g (by simp [link,hg]) P closed,cert⟩

theorem bound {sem : String → V → Prop} {ev : S → V → S → Prop}
    (h : accept rules xs live e = true)
    (closed : Closed rules P)
    (given : P e.slot → ∀ x, input = some x → has sem e.cert.supplied x)
    (contract : (∀ g ∈ e.groups, P g) → ∀ x u, ev s x u → has sem e.cert.fallback x)
    (binding : Bind ev input s v t) : has sem e.cert.entry v := by
  obtain ⟨slot,groups,ok⟩ := grounded h closed
  exact EntryJoin.sound ok (given slot) (contract groups) binding
#print axioms bound
end GuardedEntry

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (rs,xs,live,es) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List Rule × Trace × List String × List GuardedEntry.Evidence))
  IO.println (Lean.toJson (es.map (GuardedEntry.accept rs xs live))).compress
