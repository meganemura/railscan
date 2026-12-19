import PathSummary
open Body BreakWrite EachFirst
namespace GuardedWrite

inductive Code where
  | skip | abort | forget | flip
  | set (b : Bool)
  | writeCell (op : Op)
  | seq (p q : Code)
  | test (yes no : Code)
  deriving Lean.FromJson

inductive Run : Code → Bool → Map → Bool → Map → Prop
  | skip : Run .skip b m b m
  | forget : Run .forget b m c m
  | flip : Run .flip b m (!b) m
  | set : Run (.set c) b m c m
  | store : Effect op m n → Run (.writeCell op) b m b n
  | seq : Run p b m c mid → Run q c mid d n → Run (.seq p q) b m d n
  | yes : Run p true m c n → Run (.test p q) true m c n
  | no : Run q false m c n → Run (.test p q) false m c n

abbrev Key := Bool × Option Atom
abbrev States := List Key

def infer : Code → States → States
  | .skip,d => d
  | .abort,_ => []
  | .forget,d => (d.flatMap fun k => [(true,k.2),(false,k.2)]).eraseDups
  | .flip,d => d.map (fun k => (!k.1,k.2))
  | .set b,d => (d.map (fun k => (b,k.2))).eraseDups
  | .writeCell op,d => (d.map (fun k => (k.1,after k.2 op))).eraseDups
  | .seq p q,d => infer q (infer p d)
  | .test p q,d =>
    (infer p (d.filter Prod.fst) ++ infer q (d.filter fun k => !k.1)).eraseDups

def holds (b : Bool) (m : Map) (d : States) :=
  ∃ a, (b,a) ∈ d ∧ valid m a

theorem sound (run : Run p b m c n) (init : holds b m d) :
    holds c n (infer p d) := by
  induction run generalizing d with
  | skip => exact init
  | seq _ _ a b => exact b (a init)
  | yes _ ih =>
    obtain ⟨a,h,v⟩ := init
    obtain ⟨x,r,z⟩ := ih (d := d.filter Prod.fst) ⟨a,List.mem_filter.mpr ⟨h,rfl⟩,v⟩
    exact ⟨x,List.mem_eraseDups.mpr (List.mem_append_left _ r),z⟩
  | no _ ih =>
    obtain ⟨a,h,v⟩ := init
    obtain ⟨x,r,z⟩ := ih (d := d.filter fun k => !k.1) ⟨a,List.mem_filter.mpr ⟨h,rfl⟩,v⟩
    exact ⟨x,List.mem_eraseDups.mpr (List.mem_append_right _ r),z⟩
  | store e =>
    obtain ⟨a,h,v⟩ := init
    exact ⟨_,List.mem_eraseDups.mpr (List.mem_map.mpr ⟨_,h,rfl⟩),update v e⟩
  | flip =>
    obtain ⟨a,h,v⟩ := init
    exact ⟨a,List.mem_map.mpr ⟨_,h,rfl⟩,v⟩
  | set =>
    obtain ⟨a,h,v⟩ := init
    exact ⟨a,List.mem_eraseDups.mpr (List.mem_map.mpr ⟨_,h,rfl⟩),v⟩
  | @forget b m c =>
    obtain ⟨a,h,v⟩ := init
    refine ⟨a,List.mem_eraseDups.mpr (List.mem_flatMap.mpr ⟨_,h,?_⟩),v⟩
    cases c <;> simp

#print axioms sound

def initial : States := [(true,some .text),(false,some .text)]

def project (p : Code) : Option (List String) :=
  let out := infer p initial
  if out.isEmpty || out.any (fun k => k.2.isNone) then none
  else some ((out.filterMap (fun k => k.2.map label)).eraseDups)

theorem projected (run : Run p b (write m "@saved" (value .text)) c n)
    (ok : project p = some ts) :
    ∃ t ∈ ts, accepts t (Body.read n "@saved") := by
  have init : holds b (write m "@saved" (value .text)) initial := by
    refine ⟨some .text,?_,fun _ h => by cases h; rfl⟩
    cases b <;> simp [initial]
  obtain ⟨a,h,v⟩ := sound run init
  unfold project at ok
  simp only at ok
  split at ok
  · contradiction
  · rename_i pass
    cases ok
    cases a with
    | none =>
      have bad : (infer p initial).any (fun k => k.2.isNone) = true :=
        List.any_eq_true.mpr ⟨_,h,rfl⟩
      simp [bad] at pass
    | some x =>
      refine ⟨label x,List.mem_eraseDups.mpr (List.mem_filterMap.mpr ⟨_,h,rfl⟩),?_⟩
      rw [v x rfl]
      cases x <;> trivial
#print axioms projected
end GuardedWrite

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List GuardedWrite.Code))
  IO.println (Lean.toJson (rows.map GuardedWrite.project)).compress

namespace GuardedWrite
def witnesses (P : Bool → Map → Prop) (d : States) :=
  ∀ b k, (b,k) ∈ d → ∀ v, PathSummary.denotes k v →
    ∃ m, P b m ∧ Body.read m "@saved" = v

def image (p : Code) (P : Bool → Map → Prop) (c : Bool) (n : Map) :=
  ∃ b m, P b m ∧ Run p b m c n

theorem precise (p : Code) (pre : witnesses P d) :
    witnesses (image p P) (infer p d) := by
  induction p generalizing P d with
  | skip =>
    intro b k h v hv
    obtain ⟨m,hm,r⟩ := pre b k h v hv
    exact ⟨m,⟨b,m,hm,.skip⟩,r⟩
  | abort => intro b k h; cases h
  | forget =>
    intro b k h v hv
    obtain ⟨⟨c,a⟩,mem,edge⟩ := List.mem_flatMap.mp (List.mem_eraseDups.mp h)
    have eq : k = a := by simp at edge; grind
    subst k
    obtain ⟨m,hm,r⟩ := pre c a mem v hv
    exact ⟨m,⟨c,m,hm,.forget⟩,r⟩
  | flip =>
    intro b k h v hv
    obtain ⟨⟨c,a⟩,mem,eq⟩ := List.mem_map.mp h
    cases eq
    obtain ⟨m,hm,r⟩ := pre c a mem v hv
    exact ⟨m,⟨c,m,hm,.flip⟩,r⟩
  | set x =>
    intro b k h v hv
    obtain ⟨⟨c,a⟩,mem,eq⟩ := List.mem_map.mp (List.mem_eraseDups.mp h)
    cases eq
    obtain ⟨m,hm,r⟩ := pre c a mem v hv
    exact ⟨m,⟨c,m,hm,.set⟩,r⟩
  | writeCell op =>
    intro b k h v hv
    obtain ⟨⟨c,a⟩,mem,eq⟩ := List.mem_map.mp (List.mem_eraseDups.mp h)
    cases eq
    obtain ⟨x,hx,go⟩ := PathSummary.one a op v hv
    obtain ⟨m,hm,r⟩ := pre c a mem x hx
    obtain ⟨n,e,z⟩ := go m r
    exact ⟨n,⟨c,m,hm,.store e⟩,z⟩
  | seq p q l r =>
    intro b k h v hv
    obtain ⟨n,⟨c,u,⟨a,m,hm,f⟩,g⟩,z⟩ := r (l pre) b k h v hv
    exact ⟨n,⟨a,m,hm,.seq f g⟩,z⟩
  | test p q l r =>
    intro b k h v hv
    rcases List.mem_append.mp (List.mem_eraseDups.mp h) with hl|hr
    · have w : witnesses (fun a m => a = true ∧ P a m) (d.filter Prod.fst) := by
        intro a x mem y e
        obtain ⟨s,g⟩ := List.mem_filter.mp mem
        obtain ⟨m,z,t⟩ := pre a x s y e
        exact ⟨m,⟨g,z⟩,t⟩
      obtain ⟨n,⟨a,m,⟨eq,z⟩,f⟩,g⟩ := l w b k hl v hv
      subst a
      exact ⟨n,⟨true,m,z,.yes f⟩,g⟩
    · have w : witnesses (fun a m => a = false ∧ P a m) (d.filter fun k => !k.1) := by
        intro a x mem y e
        obtain ⟨s,g⟩ := List.mem_filter.mp mem
        obtain ⟨m,z,t⟩ := pre a x s y e
        exact ⟨m,⟨by simpa using g,z⟩,t⟩
      obtain ⟨n,⟨a,m,⟨eq,z⟩,f⟩,g⟩ := r w b k hr v hv
      subst a
      exact ⟨n,⟨false,m,z,.no f⟩,g⟩

#print axioms precise
end GuardedWrite

namespace GuardedWrite
theorem reached (m : Map) (p : Code) (b : Bool) (v : V) :
    (∃ a n, Run p a (write m "@saved" (value .text)) b n ∧ Body.read n "@saved" = v) ↔
    ∃ k, (b,k) ∈ infer p initial ∧ PathSummary.denotes k v := by
  constructor
  · rintro ⟨a,n,h,rfl⟩
    exact sound h ⟨some .text,by cases a <;> simp [initial],fun _ e => by cases e; rfl⟩
  · rintro ⟨k,h,z⟩
    have pre : witnesses (fun _ heap => heap = write m "@saved" (value .text)) initial := by
      intro c x mem y eq
      have : x = some .text := by simp [initial] at mem; grind
      subst x
      exact ⟨_,rfl,(eq _ rfl).symm⟩
    obtain ⟨n,⟨a,u,rfl,run⟩,g⟩ := precise p pre b k h v z
    exact ⟨a,n,run,g⟩
#print axioms reached
end GuardedWrite
