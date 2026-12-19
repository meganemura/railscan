import Shop
import Normal

namespace AppRBS.Predicate
open Shop

-- This grammar models the class finder followed by an instance
-- method reading an association and applying a predicate. These are
-- names of obligations, not evidence that those obligations hold.
def finder := ["wrapper","receiver","lexical_scope","relation_scope","hit",
  "reentry","raise_on_miss","argument_effects","constant_binding"]
def link := ["effective_instance","exact_callee","association_reader","proxy_exists"]
def required := finder ++ link

def covers (facts names : List String) := names.all (facts.contains ·)

def candidate (h : Head) (rows : List Member) (facts : List String) :=
  binds h rows "bool" && covers facts required

inductive Value where
  | boolean (b : Bool)
  | foreign
  deriving DecidableEq

-- The arbitrary branch represents a dispatch that can no longer
-- rely on the association or its public exists? contract.
inductive Body : Bool → Value → Prop where
  | existsResult (b : Bool) : Body true (.boolean b)
  | replaced (v : Value) : Body false v

-- Only normal returns execute the continuation. No row existence
-- or non-null primary key is assumed by the association contract.
inductive Exec (facts : List String) : Value → Prop where
  | resume {out v} :
      Finder.Run true (covers facts finder) out →
      out ≠ .raised →
      (∀ id saved, out = .record id saved → Body (covers facts link) v) →
      Exec facts v

theorem sound {h rows facts v} (ok : candidate h rows facts = true)
    (path : Exec facts v) :
    rows = [⟨h.owner,Shop.render h "bool"⟩] ∧ ∃ b, v = .boolean b := by
  simp only [candidate,binds,required,covers,List.all_append,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.1,?_⟩
  cases path with
  | @resume out _ find normal k =>
    have bound := Finder.sound find ok.2.1
    cases out with
    | record id saved =>
      have body := k id saved rfl
      have stable : covers facts link = true := ok.2.2
      rw [stable] at body
      cases body with
      | existsResult b => exact ⟨b,rfl⟩
    | raised => contradiction
    | absent | other => simp [Finder.allowed] at bound

-- Completeness in this adversarial abstraction. For every missing
-- obligation the model admits a normal result outside bool.
theorem counter {facts} (gap : covers facts required = false) :
    Exec facts .foreign := by
  have split : (covers facts finder && covers facts link) = false := by
    simpa [required,covers] using gap
  cases hf : covers facts finder with
  | false =>
    apply Exec.resume (out := .other)
    · rw [hf]; exact .unknown _
    · decide
    · intros; contradiction
  | true =>
    have hl : covers facts link = false := by simpa [hf] using split
    apply Exec.resume (out := .record false false)
    · rw [hf]; exact .hit _ _
    · decide
    · intros; rw [hl]; exact .replaced _

#print axioms sound
#print axioms counter
end AppRBS.Predicate
