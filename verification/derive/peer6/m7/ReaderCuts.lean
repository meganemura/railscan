import LbReaders
namespace ReaderCuts
open LbReaders

def Agrees (a b : Slots) (w : Write) : Prop :=
  ∀ i, w.index = some i → a[i]? = b[i]?

theorem stablePayload (eq : Agrees a b w) : payload a w = payload b w := by
  cases h : w.index with
  | none => simp [payload,h]
  | some i => simp [payload,h,eq i h]

theorem stableMap (ws : List Write) (eq : ∀ w ∈ ws, Agrees a b w) :
    ws.mapM (payload a) = ws.mapM (payload b) := by
  induction ws with
  | nil => rfl
  | cons w ws ih =>
    simp only [List.mapM_cons, stablePayload (eq w (by simp)),
      ih (fun v hv => eq v (List.mem_cons_of_mem _ hv))]

theorem stableReader (eq : ∀ w ∈ f.writes, Agrees a b w) :
    derive closed a e f = derive closed b e f := by
  unfold derive
  rw [stableMap _ eq]
#print axioms stableReader
end ReaderCuts
open LbReaders
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "parser.json")) >>= Lean.fromJson? (α := List Field))
  let a ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "slots.json")) >>= Lean.fromJson? (α := Slots))
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "isolated.json")) >>= Lean.fromJson? (α := Slots))
  unless a.size == 1143 && b.size == 1143 && fields.length == 33 && b[977]? == some none do
    throw (IO.userError "inventory")
  for f in fields do
    for w in f.writes do
      if let some i := w.index then
        unless i < a.size && a[i]? == b[i]? && b[i]?.join.isSome do throw (IO.userError "support")
    for closed in [false,true] do
      for x in [false,true] do
        for g in [false,true] do
          for r in [false,true] do
            let env : ReaderBypass.Entry := ⟨x,g,r⟩
            unless derive closed a env f == derive closed b env f do throw (IO.userError "drift")
