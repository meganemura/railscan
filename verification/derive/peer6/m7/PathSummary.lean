import BreakPaths
open Body BreakPaths BreakWrite BreakUse EachFirst
namespace PathSummary

inductive Program where
  | skip | abort
  | effect (op : Op)
  | seq (p q : Program)
  | branch (p q : Program)
  deriving Lean.FromJson

inductive Run : Program → Map → Map → Prop
  | skip : Run .skip m m
  | effect : Effect op m n → Run (.effect op) m n
  | seq : Run p m u → Run q u n → Run (.seq p q) m n
  | left : Run p m n → Run (.branch p q) m n
  | right : Run q m n → Run (.branch p q) m n

abbrev Domain := List (Option Atom)

def analyze : Program → Domain → Domain
  | .skip,d => d
  | .abort,_ => []
  | .effect op,d => (d.map (fun a => after a op)).eraseDups
  | .seq p q,d => analyze q (analyze p d)
  | .branch p q,d => (analyze p d ++ analyze q d).eraseDups

def Holds (m : Map) (d : Domain) := ∃ a ∈ d, valid m a

theorem sound (run : Run p m n) (initial : Holds m d) :
    Holds n (analyze p d) := by
  induction run generalizing d with
  | skip => exact initial
  | effect h =>
    obtain ⟨a,mem,pre⟩ := initial
    exact ⟨_,List.mem_eraseDups.mpr (List.mem_map.mpr ⟨a,mem,rfl⟩),update pre h⟩
  | seq _ _ l r => exact r (l initial)
  | left _ ih =>
    obtain ⟨a,h,v⟩ := ih initial
    exact ⟨a,List.mem_eraseDups.mpr (List.mem_append_left _ h),v⟩
  | right _ ih =>
    obtain ⟨a,h,v⟩ := ih initial
    exact ⟨a,List.mem_eraseDups.mpr (List.mem_append_right _ h),v⟩

def denotes (k : Option Atom) (v : V) := ∀ a, k = some a → v = value a

theorem one (a : Option Atom) (op : Op) (v : V) (h : denotes (after a op) v) :
    ∃ x, denotes a x ∧ ∀ m, Body.read m "@saved" = x →
      ∃ n, Effect op m n ∧ Body.read n "@saved" = v := by
  have witness : ∃ x, denotes a x := by
    cases a with
    | none => exact ⟨.null,fun _ e => by contradiction⟩
    | some b => exact ⟨value b,fun _ e => by cases e; rfl⟩
  obtain ⟨x,hx⟩ := witness
  cases op with
  | «opaque» => exact ⟨x,hx,fun m _ => ⟨write m "@saved" v,.havoc,rfl⟩⟩
  | store k b =>
    by_cases eq : k = "@saved"
    · subst k
      have hv := h b rfl
      subst v
      exact ⟨x,hx,fun m _ => ⟨_,.store,rfl⟩⟩
    · simp only [after,beq_eq_false_iff_ne.mpr eq,Bool.false_eq_true,ite_false] at h
      refine ⟨v,h,fun m hm => ⟨_,.store,?_⟩⟩
      simpa [Body.read,write,List.lookup,beq_eq_false_iff_ne.mpr (Ne.symm eq),keep eq] using hm

#print axioms sound

theorem exactState (p : Program) (found : k ∈ analyze p d) (out : denotes k v) :
    ∃ a ∈ d, ∃ x, denotes a x ∧ ∀ m, Body.read m "@saved" = x →
      ∃ n, Run p m n ∧ Body.read n "@saved" = v := by
  induction p generalizing d k v with
  | skip => exact ⟨k,found,v,out,fun m h => ⟨m,.skip,h⟩⟩
  | abort => cases found
  | effect op =>
    obtain ⟨a,h,rfl⟩ := List.mem_map.mp (List.mem_eraseDups.mp found)
    obtain ⟨x,hx,run⟩ := one a op v out
    refine ⟨a,h,x,hx,fun m hm => ?_⟩
    obtain ⟨n,r,z⟩ := run m hm
    exact ⟨n,.effect r,z⟩
  | seq p q l r =>
    obtain ⟨b,hb,y,hy,second⟩ := r found out
    obtain ⟨a,ha,x,hx,first⟩ := l hb hy
    refine ⟨a,ha,x,hx,fun m hm => ?_⟩
    obtain ⟨mid,h1,u⟩ := first m hm
    obtain ⟨n,h2,z⟩ := second mid u
    exact ⟨n,.seq h1 h2,z⟩
  | branch p q l r =>
    rcases List.mem_append.mp (List.mem_eraseDups.mp found) with a|b
    · obtain ⟨c,h,x,hx,run⟩ := l a out
      refine ⟨c,h,x,hx,fun m hm => ?_⟩
      obtain ⟨n,h1,z⟩ := run m hm
      exact ⟨n,.left h1,z⟩
    · obtain ⟨c,h,x,hx,run⟩ := r b out
      refine ⟨c,h,x,hx,fun m hm => ?_⟩
      obtain ⟨n,h1,z⟩ := run m hm
      exact ⟨n,.right h1,z⟩

#print axioms exactState

theorem complete (p : Program) (a : Atom) (m : Map) (v : V) :
    (∃ n, Run p (write m "@saved" (value a)) n ∧ Body.read n "@saved" = v) ↔
      ∃ k ∈ analyze p [some a], denotes k v := by
  constructor
  · rintro ⟨n,run,rfl⟩
    exact sound run ⟨some a,.head _,fun _ h => by cases h; rfl⟩
  · rintro ⟨k,mem,h⟩
    obtain ⟨b,hb,x,hx,run⟩ := exactState p mem h
    have e := List.mem_singleton.mp hb
    subst b
    exact run _ (hx a rfl).symm

def project (p : Program) : Option (List String) :=
  let d := analyze p [some .text]
  if d.isEmpty || d.contains none then none else some (d.filterMap (·.map label))

#print axioms complete
end PathSummary
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List PathSummary.Program))
  IO.println (Lean.toJson (rows.map PathSummary.project)).compress
