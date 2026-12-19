import ScopedForward
open ScopedForward
namespace StoragePhase

inductive Value where
  | disk | registry | other | nil | classes (xs : List String)
  deriving DecidableEq

structure State where
  service : Value
  services : Value

def boot : State := ⟨.disk, .registry⟩

inductive Trace : State → Prop
  | start : Trace boot
  | unrelated : Trace s → Trace s
  | reload : Trace s → Trace boot

theorem configured (ok : Trace s) : s = boot := by
  induction ok with
  | start | reload => rfl
  | unrelated _ ih => exact ih

inductive API where
  | service | services | register
  deriving Lean.FromJson, DecidableEq

-- On normal completion Array#reverse_each with a block returns the receiver.
inductive Returns (s : State) : API → Value → Prop
  | service : Returns s .service s.service
  | services : Returns s .services s.services
  | register (descendants : List String) (ignored : List Value) :
      Returns s .register (.classes ("::ActiveStorage::Attachment" :: descendants))

def result : API → String
  | .service => "::ActiveStorage::Service::DiskService"
  | .services => "::ActiveStorage::Service::Registry"
  | .register => "::Array[singleton(::ActiveStorage::Attachment)]"

def fits (ty : String) : Value → Prop
  | .disk => ty = result .service
  | .registry => ty = result .services
  | .classes xs => ty = result .register ∧ ∀ x ∈ xs, x = "::ActiveStorage::Attachment"
  | _ => False

def Permitted (s : State) (kind : API) (v : Value) :=
  Returns s kind v ∧ (kind ≠ .register → Trace s) ∧
  (∀ xs, v = .classes xs → kind = .register → xs.tail = [])

theorem normal (h : Permitted s kind v) : fits (result kind) v := by
  rcases h with ⟨run,phase,closed⟩
  cases run with
  | service | services => rw [configured (phase (by decide))]; rfl
  | register ds _ =>
    have eq : ds = [] := closed _ rfl rfl
    simp [eq,fits]

structure Row where
  cert : Cert
  kind : API
  deriving Lean.FromJson

def verify (r : Row) := check r.cert && result r.kind == r.cert.expected

theorem scopedRead {A : Type} {a : A} {s t : State} {v : Value}
    {call : Dispatch State A Value} {enter leave : State → State → Prop}
    (ok : verify row = true)
    (bridge : ∀ s a v t, call row.cert.target s a v t → Permitted s row.kind v)
    (run : Normal call enter leave row.cert.resolved s a v t) :
    fits row.cert.decoded v := by
  simp only [verify,Bool.and_eq_true,beq_iff_eq] at ok
  exact sound call (fun _ _ _ => True) (fun ty _ x => fits ty x)
    ok.1 (fun _ _ _ _ _ _ h => ok.2 ▸ normal (bridge _ _ _ _ h))
    (fun _ _ _ _ h => h) (fun _ _ _ _ h => h) trivial run

example : ¬ Trace ⟨.nil,.registry⟩ := by
  intro h
  have e := configured h
  cases e
example : ¬ fits (result .register) (.classes ["::ActiveStorage::Attachment","::Sub"]) := by
  simp [fits]
#print axioms scopedRead
end StoragePhase

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List StoragePhase.Row))
  IO.println (Lean.toJson (cases.map StoragePhase.verify)).compress
