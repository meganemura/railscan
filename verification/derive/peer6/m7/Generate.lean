import AccessorCore
open Body Terminal Correlated Accessor
namespace Generate

def accepts : Expr → Bool
  | .node "seq" "" [.node "call" key [recv]] =>
    (key.splitOn ":")[3]? == some "join" && Choice.guardOK 32 recv
  | _ => false

-- Site-specific normal-return contract. Receiver lookup as Array#join
-- and the mapping of Integer#times to a finite stream are obligations.
def Join (w : World) (body : Expr) :=
  ∀ k r, body = direct k r [] → ∀ recv argv before v after,
    w.send k recv argv before = some (.ok v,after) → IsText v

theorem stringResult (ok : accepts b = true) (api : Join w b)
    (run : Allows w n b s (.normal v) t) : IsText v := by
  unfold accepts at ok
  split at ok
  · simp only [Bool.and_eq_true] at ok
    obtain ⟨recv,argv,h,sent⟩ :=
      terminal (noReturn (Choice.guardSound _ _ ok.2) (by simp)) run
    exact api _ _ rfl _ _ _ _ _ sent
  · contradiction

-- Each dynamic write needs the corresponding producer execution;
-- the produced value is passed unchanged through the approval guard.
def Origin (b : Expr) (e : Write) :=
  ∃ w n s t, Join w b ∧ Allows w n b s (.normal e.value) t

theorem fromWrites {events : List Write} {initial : Heap} (ok : accepts b = true) (loc : Loc) (xs : List Source)
    (site : Source) (present : site ∈ xs)
    (origin : ∀ e ∈ events, e.loc = loc → e.site = site.id ∧ Origin b e)
    (entry : initial loc = .null) :
    Allowed true ((events.foldl update initial) loc) := by
  apply history (.inr ⟨rfl,entry⟩)
  intro e mem same
  obtain ⟨id,w,n,s,t,api,run⟩ := origin e mem same
  exact ⟨site,present,id.symm,.inl (stringResult ok api run)⟩
#print axioms stringResult
#print axioms fromWrites
end Generate

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let body ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := Expr))
  unless Generate.accepts body do throw (IO.userError "no join contract")
  IO.println "::String"
