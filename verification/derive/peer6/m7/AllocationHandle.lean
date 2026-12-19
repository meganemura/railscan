import LbReaders
namespace AllocationHandle
open ReaderBypass
inductive Factory where
  | ordinary | raw | dynamic
  deriving Lean.FromJson, DecidableEq
inductive Handle where
  | bound (owner : String) (ctor : Factory)
  | unbound (ctor : Factory)
  | opaque
  deriving Lean.FromJson
inductive Action where
  | capture (target : String) (handle : Handle)
  | copy (target source : String)
  | bindTo (target source owner : String)
  | invoke (source : String)
  | escape (source : String)
  deriving Lean.FromJson

abbrev Env := String → Handle
def bindHandle (h : Handle) (o : String) :=
  match h with
  | .unbound c => Handle.bound o c
  | _ => .opaque

def put (env : Env) (x : String) (h : Handle) : Env :=
  fun k => if k = x then h else env k

def update (e : Env) : Action → Env
  | .capture x h => put e x h
  | .copy x y => put e x (e y)
  | .bindTo x y o => put e x (bindHandle (e y) o)
  | _ => e

def risk (owner : String) : Handle → Bool
  | .bound o c => owner == o && c != .ordinary
  | .unbound c => c != .ordinary
  | .opaque => true

def alarm (owner : String) (e : Env) : Action → Bool
  | .invoke x | .escape x => risk owner (e x)
  | _ => false

def scan (o : String) (e : Env) : List Action → Bool
  | [] => false
  | a :: xs => alarm o e a || scan o (update e a) xs

inductive MayAllocate (o : String) : Handle → Prop where
  | raw : MayAllocate o (.bound o .raw)
  | dynamic : MayAllocate o (.bound o .dynamic)
  | later : c ≠ .ordinary → MayAllocate o (.unbound c)
  | opaque : MayAllocate o .opaque

inductive Exposed (o : String) : Env → List Action → Prop where
  | invoke : MayAllocate o (e x) → Exposed o e (.invoke x :: xs)
  | escape : MayAllocate o (e x) → Exposed o e (.escape x :: xs)
  | later : Exposed o (update e a) xs → Exposed o e (a :: xs)

theorem detects (h : MayAllocate o k) : risk o k = true := by
  cases h <;> simp_all [risk]
theorem sound (h : Exposed o e xs) : scan o e xs = true := by
  induction h with
  | invoke m | escape m => simp [scan,alarm,detects m]
  | later _ ih => simp [scan,ih]

theorem nonNilExcludes (yes : nonNil ⟨scan o e xs,g,r⟩ = true) : ¬ Exposed o e xs := by
  intro h
  simp [nonNil,sound h] at yes

theorem preserved (ne : x ≠ y) : put e x h y = e y := by simp [put,Ne.symm ne]
#print axioms nonNilExcludes
end AllocationHandle

namespace AllocationHandle
theorem completeRisk (h : risk o k = true) : MayAllocate o k := by
  cases k with
  | «opaque» => exact .opaque
  | unbound c => exact .later (by simpa [risk] using h)
  | bound n c =>
    cases c <;> simp [risk] at h
    · subst n; exact .raw
    · subst n; exact .dynamic

theorem completeScan (h : scan o e xs = true) : Exposed o e xs := by
  induction xs generalizing e with
  | nil => contradiction
  | cons a xs ih =>
    rcases Bool.or_eq_true_iff.mp h with first | later
    · cases a <;> simp only [alarm] at first
      all_goals first | contradiction | exact .invoke (completeRisk first) | exact .escape (completeRisk first)
    · exact .later (ih later)

theorem widens {f : LbReaders.Field} (h : Exposed f.owner e xs)
    (ok : LbReaders.derive closed slots ⟨scan f.owner e xs,g,r⟩ f = some ts) :
    "nil" ∈ ts := LbReaders.sound ok (.absent (.inr (.bypass (sound h))))
#print axioms widens
end AllocationHandle

open AllocationHandle LbReaders
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "closed.json")) >>= Lean.fromJson? (α := List Field))
  let slots ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "slots.json")) >>= Lean.fromJson? (α := Slots))
  let runs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "handles.json")) >>= Lean.fromJson? (α := List (List Action)))
  for xs in runs, i in [:runs.length] do
    let mut text := ""
    for o in (fields.map Field.owner).eraseDups do
      let env : ReaderBypass.Entry := ⟨scan o (fun _ => .opaque) xs,true,false⟩
      let mut lines := ""
      for f in fields.filter (·.owner == o) do
        if let some ts := derive true slots env f then
          lines := lines ++ "  def " ++ f.name ++ ": () -> (" ++ String.intercalate " | " ts ++ ")\n"
      if !lines.isEmpty then text := text ++ "class " ++ o ++ "\n" ++ lines ++ "end\n"
    IO.FS.writeFile (dir ++ s!"handle{i}.rbs") text
