namespace Permit

-- Each path is supplied by the independent demand side, never by the
-- proposer. Site includes source identity, caller, root and branch.
inductive Write where
  | literal | external | callback
  deriving DecidableEq
structure Path where
  site : String
  write : Write
  deriving DecidableEq

-- Evidence must establish each obligation at this particular send.
-- Absence of evidence cannot be represented by a positive observation.
inductive Need where
  | activeContract | exactDefinition | completeReceivers | ordinaryParams
  | setter | initialize | helper | permit | filters | factoryClass
  | freshAllocation | permitBang | stable | noRefinement | symbolsOnly
  | directReturn | noUntyped | ordinaryEntry
  deriving DecidableEq

structure Row where
  owner : String
  caller : String
  path : Path
  proved : List Need

def required : List Need :=
  [.activeContract, .exactDefinition, .completeReceivers, .ordinaryParams,
   .setter, .initialize, .helper, .permit, .filters, .factoryClass,
   .freshAllocation, .permitBang, .stable, .noRefinement, .symbolsOnly,
   .directReturn, .noUntyped, .ordinaryEntry]

def ready (owner caller : String) (p : Path) (rows : List Row) : Bool :=
  decide (p.write = .literal) &&
  rows.any fun r => decide (r.path = p ∧ r.proved = required ∧ r.owner = owner ∧ r.caller = caller)

-- The demand binds the exact application member. Only a zero-argument
-- instance caller is supported. No type for a key or for require.
structure Demand where
  owner : String
  caller : String
  paths : List Path

def declaration (d : Demand) : String :=
  "class " ++ d.owner ++ "\n  def " ++ d.caller ++
  ": () -> ::ActionController::Parameters\nend\n"

def accepts (d : Demand) (rows : List Row) (rbs : String) : Bool :=
  decide (d.paths ≠ [] ∧ declaration d = rbs) && d.paths.all (fun p => ready d.owner d.caller p rows)

-- The API premise concerns the normal result of an eligible Rails
-- send only. The application return is a separate relation.
structure World (V : Type) where
  fact : String → String → Path → Need → Prop
  standard : V → Prop
  parameters : V → Prop
  send : Path → V → V → Prop
  returns : Demand → V → Prop

variable {V : Type} (w : World V)

def Facts (rows : List Row) : Prop :=
  ∀ r ∈ rows, ∀ n ∈ r.proved, w.fact r.owner r.caller r.path n

def Eligible (d : Demand) (p : Path) : Prop := ∀ n ∈ required, w.fact d.owner d.caller p n

-- Explicit trust boundaries for the abstract execution and Rails.
def Installation : Prop :=
  ∀ (d : Demand) p x y, p.write = Write.literal → Eligible w d p → w.send p x y → w.standard x

def RailsPermit : Prop :=
  ∀ (d : Demand) p x y, w.standard x → Eligible w d p → w.send p x y → w.parameters y

def Covered (d : Demand) : Prop :=
  ∀ y, w.returns d y → ∃ p ∈ d.paths, ∃ x, w.send p x y

theorem sound {d rows rbs} (ok : accepts d rows rbs = true)
    (facts : Facts w rows) (cover : Covered w d)
    (install : Installation w) (api : RailsPermit w) :
    d.paths ≠ [] ∧ declaration d = rbs ∧ ∀ y, w.returns d y → w.parameters y := by
  obtain ⟨shape, all⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨nonempty, bytes⟩ := of_decide_eq_true shape
  refine ⟨nonempty, bytes, ?_⟩
  intro y ret
  obtain ⟨p, hp, x, call⟩ := cover y ret
  obtain ⟨literal, witness⟩ := Bool.and_eq_true_iff.mp (List.all_eq_true.mp all p hp)
  obtain ⟨r, hr, check⟩ := List.any_eq_true.mp witness
  obtain ⟨same, needs, owner, caller⟩ := of_decide_eq_true check
  have valid : Eligible w d p := by
    intro n hn
    subst p
    have h := facts r hr n (needs.symm ▸ hn)
    rw [owner, caller] at h
    exact h
  exact api d p x y (install d p x y (of_decide_eq_true literal) valid call) valid call

#print axioms sound
end Permit
