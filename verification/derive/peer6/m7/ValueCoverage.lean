import PathSemantics
namespace ValueCoverage
open LbReaders
inductive Owner where
  | comment | hat | message | mail | story

def singleton : Owner → String
  | .comment => "singleton(::Comment)"
  | .hat => "singleton(::Hat)"
  | .message => "singleton(::Message)"
  | .mail => "singleton(::ModMail)"
  | .story => "singleton(::Story)"

inductive V where
  | old (v : PathSemantics.Value)
  | symbol (name : String)
  | duration (seconds : Int)
  | time (epoch : Int)
  | zone (epoch : Int) (zone : String)
  | klass (o : Owner)

def tag : V → String
  | .old v => PathSemantics.tag v
  | .symbol _ => "::Symbol"
  | .duration _ => "::ActiveSupport::Duration"
  | .time _ => "::Time"
  | .zone _ _ => "::ActiveSupport::TimeWithZone"
  | .klass o => singleton o

inductive Input : String → V → Prop where
  | text : Input "::String" (.old (.str s))
  | number : Input "::Integer" (.old (.num n))
  | day : Input "::ActiveSupport::Duration" (.duration n)
  | someText : Input "::String?" (.old (.str s))
  | noText : Input "::String?" (.old .nil)
  | opt : Input "::String | nil" (.old (.str s))
  | absent : Input "::String | nil" (.old .nil)
  | user : Input "::User | nil" (.old (.user u))
  | guest : Input "::User | nil" (.old .nil)
  | clock : Input "::Time | ::ActiveSupport::TimeWithZone" (.time n)
  | localTime : Input "::Time | ::ActiveSupport::TimeWithZone" (.zone n z)

def family := "singleton(::Comment) | singleton(::Hat) | singleton(::Message) | singleton(::ModMail) | singleton(::Story)"
def link (slots : Slots) (w : Write) (ty : String) :=
  ∃ i, w.index = some i ∧ slots[i]? = some (some ty)

inductive Eval (slots : Slots) (w : Write) : V → Prop where
  | base : PathSemantics.Result w.kind v → Eval slots w (.old v)
  | literal : w.kind = "integer" → Eval slots w (.old (.num n))
  | sym : w.kind = "symbol" → Eval slots w (.symbol s)
  | classArg : w.kind = "classInput" → link slots w family → Eval slots w (.klass o)
  | value : (w.kind = "arg" ∨ w.kind = "call") → link slots w ty → Input ty v → Eval slots w v

theorem includes (step : Eval slots w v) (ok : payload slots w = some ts) : tag v ∈ ts := by
  cases step with
  | base r => exact PathSemantics.rule r ok
  | literal h | sym h => simp [payload,h] at ok; subst ts; simp [tag,PathSemantics.tag]
  | @classArg o h l =>
    obtain ⟨i,m,n⟩ := l
    simp [payload,h,m,n,family,guard] at ok
    subst ts
    cases o <;> simp [tag,singleton]
  | value h l r =>
    obtain ⟨i,m,n⟩ := l
    rcases h with h|h <;> cases r <;> simp [payload,h,m,n] at ok <;> subst ts <;>
      simp [tag,PathSemantics.tag]
#print axioms includes
end ValueCoverage
namespace ValueCoverage
open LbReaders
inductive Run (slots : Slots) (e : ReaderBypass.Entry) (f : Field) : List V → V → Prop where
  | blank : (f.writes.any Write.init = false ∨ ReaderBypass.Reaches e none) →
      Run slots e f [] (.old .nil)
  | init : w ∈ f.writes → w.init = true → Eval slots w v → Run slots e f [] v
  | store : Run slots e f xs u → w ∈ f.writes → Eval slots w v → Run slots e f (u :: xs) v
  | inc : Run slots e f xs (.old (.num n)) → w ∈ f.writes → w.kind = "inc" →
      Run slots e f (.old (.num n) :: xs) (.old (.num (n+1)))

theorem history (ok : derive closed slots e f = some ts)
    (run : Run slots e f xs v) : History slots e f closed (xs.map tag) (tag v) := by
  obtain ⟨_,h,_⟩ := emitted ok
  induction run with
  | blank b => exact .initial b
  | init m i r =>
    obtain ⟨_,_,p⟩ := hasPayload h m
    exact .constructed m i p (includes r p)
  | store _ m r ih =>
    obtain ⟨_,_,p⟩ := hasPayload h m
    exact .write m p (includes r p) ih
  | inc _ _ _ ih => exact .increment ih

theorem allValues (ok : derive closed slots e f = some ts)
    (run : Run slots e f xs v) : ∀ u ∈ v :: xs, tag u ∈ ts := by
  intro u mem
  exact allReads ok (history ok run) _ (List.mem_map_of_mem mem)

def providers := ["::String","::Integer","::ActiveSupport::Duration","::String?",
  "::String | nil","::User | nil","::Time | ::ActiveSupport::TimeWithZone"]

theorem provides (m : ty ∈ providers) : ∃ v, Input ty v := by
  simp [providers] at m
  rcases m with rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact ⟨_,.text (s := "")⟩
  · exact ⟨_,.number (n := 0)⟩
  · exact ⟨_,.day (n := 0)⟩
  · exact ⟨_,.noText⟩
  · exact ⟨_,.absent⟩
  · exact ⟨_,.guest⟩
  · exact ⟨_,.clock (n := 0)⟩

def ready (slots : Slots) (w : Write) : Bool :=
  let source := w.index.bind (fun i => slots[i]?.join)
  PathSemantics.admissible w || w.kind == "integer" || w.kind == "symbol" ||
    (w.kind == "classInput" && source == some family) ||
    ((w.kind == "arg" || w.kind == "call") && source.any (providers.contains ·))

theorem witness (yes : ready slots w = true) : ∃ v, Eval slots w v := by
  simp only [ready,Bool.or_eq_true,Bool.and_eq_true,beq_iff_eq] at yes
  rcases yes with (((base|lit)|sym)|⟨cls,h⟩)|⟨kind,h⟩
  · obtain ⟨v,r⟩ := PathSemantics.inhabitedRule base
    exact ⟨_,.base r⟩
  · exact ⟨_,.literal (n := 0) lit⟩
  · exact ⟨_,.sym (s := "") sym⟩
  · cases m : w.index with
    | none => simp [m] at h
    | some i =>
      cases n : slots[i]? with
      | none => simp [m,n] at h
      | some a =>
        simp [m,n] at h
        exact ⟨_,.classArg (o := .hat) cls ⟨i,m,by rw [n,h]⟩⟩
  · cases m : w.index with
    | none => simp [m] at h
    | some i =>
      cases n : slots[i]? with
      | none => simp [m,n] at h
      | some a =>
        cases a with
        | none => simp [m,n] at h
        | some ty =>
          simp [m,n] at h
          obtain ⟨_,v⟩ := provides h
          exact ⟨_,.value kind ⟨i,m,n⟩ v⟩
#print axioms allValues
#print axioms witness
end ValueCoverage
namespace ValueCoverage
open LbReaders
def covered (slots : Slots) (f : Field) :=
  f.writes.all fun w => ready slots w || (w.kind == "inc" && !w.init)

theorem nonempty (ok : covered slots f = true) (e : ReaderBypass.Entry) :
    ∃ v, Run slots e f [] v := by
  cases h : f.writes.any Write.init with
  | false => exact ⟨_,.blank (.inl h)⟩
  | true =>
    obtain ⟨w,m,i⟩ := List.any_eq_true.mp h
    have r := List.all_eq_true.mp ok w m
    simp [i] at r
    obtain ⟨v,ev⟩ := witness r
    exact ⟨v,.init m i ev⟩
#print axioms nonempty
end ValueCoverage
open ValueCoverage LbReaders
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "parser.json")) >>= Lean.fromJson? (α := List Field))
  for i in [:21] do
    let slots ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ s!"roots{i}.json")) >>= Lean.fromJson? (α := Slots))
    let mut names : List String := []
    for f in fields do
      if let some _ := derive true slots ⟨false,true,false⟩ f then
        unless covered slots f do throw (IO.userError f.name)
        names := (f.owner ++ "#" ++ f.name) :: names
    IO.FS.writeFile (dir ++ s!"values{i}.json") (Lean.toJson names).compress
