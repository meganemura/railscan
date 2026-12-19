import Lean
namespace InnerSend
structure Entry where
  key : String
  hit : Bool
  deriving Lean.FromJson
structure Cert where
  host : String
  wrapper : String
  name : String
  path : List Entry
  owner : String
  inner : String
  outer : String
  deriving Lean.FromJson

def target (xs : List Entry) := (xs.find? Entry.hit).map Entry.key

def check (c : Cert) : Bool :=
  target c.path == some c.owner && c.inner == c.outer

-- Packed arguments include keywords and the block. State may change.
variable {Args State Value : Type}
def Forward (c : Cert) (invoke : String → String → String → Args → State → Value → State → Prop)
    (a : Args) (s : State) (v : Value) (t : State) : Prop :=
  ∃ k, target c.path = some k ∧ invoke c.host k c.name a s v t

theorem preserves (c : Cert) (ok : check c = true)
    (invoke : String → String → String → Args → State → Value → State → Prop)
    (allowed : Args → State → Prop) (holds : String → Value → State → Prop)
    (valid : ∀ a s v t, allowed a s → invoke c.host c.owner c.name a s v t → holds c.inner v t)
    {a s v t} (input : allowed a s) (run : Forward c invoke a s v t) :
    holds c.outer v t := by
  simp [check] at ok
  obtain ⟨k, hk, call⟩ := run
  rw [ok.1] at hk
  cases hk
  rw [← ok.2]
  exact valid _ _ _ _ input call

theorem shadow (c : Cert) (k : String) (diff : k ≠ c.owner) :
    check {c with path := ⟨k,true⟩ :: c.path} = false := by
  simp [check, target, List.find?, diff]
end InnerSend
open InnerSend

structure Ref where
  view : String
  hosts : List String
  name : String
  result : String
  deriving Lean.FromJson

def accepts (cs : List Cert) (r : Ref) : Bool :=
  !r.hosts.isEmpty && r.hosts.all fun h =>
    cs.any fun c => c.host == h && c.name == r.name && check c && c.outer == r.result

theorem evidence {cs : List Cert} {r : Ref} (ok : accepts cs r = true)
    {h : String} (mem : h ∈ r.hosts) :
    ∃ c ∈ cs, c.host = h ∧ c.name = r.name ∧ check c = true ∧ c.outer = r.result := by
  simp only [accepts, Bool.and_eq_true, List.all_eq_true] at ok
  simpa [and_assoc] using ok.2 h mem

theorem revoke {cs : List Cert} {r : Ref} {h : String} (mem : h ∈ r.hosts) :
    accepts (cs.filter fun c => !(c.host == h && c.name == r.name)) r = false := by
  apply Bool.eq_false_iff.mpr
  intro ok
  obtain ⟨c, hc, eh, en, _⟩ := evidence ok mem
  simp [eh,en] at hc

-- A model supplies the runtime link for each selected host, including
-- the hidden send and unchanged return. It need not terminate.
theorem projected {cs : List Cert} {r : Ref} (ok : accepts cs r = true)
    {h : String} (mem : h ∈ r.hosts)
    {Args State Value : Type}
    (invoke : String → String → String → Args → State → Value → State → Prop)
    (allowed : Args → State → Prop) (holds : String → Value → State → Prop)
    {a s v t} (input : allowed a s)
    (link : ∀ c ∈ cs, c.host = h → c.name = r.name → Forward c invoke a s v t)
    (valid : ∀ c ∈ cs, c.host = h → c.name = r.name → ∀ x i y j,
      allowed x i → invoke h c.owner r.name x i y j → holds c.inner y j) :
    holds r.result v t := by
  obtain ⟨c, hc, ch, cn, checked, result⟩ := evidence ok mem
  rw [← result]
  apply preserves c checked invoke allowed holds _ input (link c hc ch cn)
  rw [ch,cn]
  exact valid c hc ch cn

#print axioms projected
#print axioms revoke
def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Cert))
  let refs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Ref))
  let (n,m,edges) ← match args.drop 2 with
    | [] => pure (121,153,265)
    | ["api"] => pure (300,380,660)
    | ["flash"] => pure (60,76,132)
    | ["cache"] => pure (62,78,134)
    | ["joint"] => pure (543,687,1191)
    | _ => throw (IO.userError "bad mode")
  unless rows.length == n && (rows.map fun c => (c.host,c.name)).eraseDups.length == n &&
    rows.all (fun c => check c && !check {c with path := ⟨"Other",true⟩ :: c.path} &&
      !check {c with outer := "untyped"}) do throw (IO.userError "invalid send")
  unless refs.length == m && (refs.map fun r => (r.view,r.name)).eraseDups.length == m &&
      refs.all (accepts rows) do throw (IO.userError "invalid projection")
  let losses := rows.map fun c =>
    let kept := rows.filter fun x => x.host != c.host || x.name != c.name
    (refs.filter fun r => !accepts kept r).length
  unless losses.sum == edges && losses.all (· > 0) do throw (IO.userError "invalid withdrawal")
  IO.println (rows.length,refs.length,losses.sum,losses.max?)
