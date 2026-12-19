import GuardSite
import DefinedField
open TokenCache Body GuardSite
namespace CacheGuard

def encode : Option Nat → V
  | none => .null
  | some t => .obj t

def represents (s : State) (key : String) (c : Cache) :=
  s.heap.lookup key = c.map encode

theorem cached (rep : represents s key (some v)) :
    Allows w (n+3) (DefinedField.cache key rhs) s (.normal (encode v)) s :=
  DefinedField.hit _ _ _ _ _ _ rep

theorem fill (rep : represents s key none)
    (init : (eval w n rhs).run s = (.ok (encode v),post)) :
    ∃ t, Allows w (n+4) (DefinedField.cache key rhs) s (.normal (encode v)) t ∧
      represents t key (some v) := by
  refine ⟨_,DefinedField.miss _ _ _ _ _ _ _ rep init,?_⟩
  simp [represents,write]

theorem linked {w : World} {s : State} {n fuel : Nat} {rhs : Expr}
    (ok : Translation.same tree (guard a b c d e f) = true)
    (state : Reach mode cache)
    (first : w.send a w.self [] s.heap = some (.ok x,h))
    (test : w.send b x [] h = some (.ok (.bool (session mode)),i))
    (second : w.send c w.self [] i = some (.ok z,j))
    (test₂ : w.send d z [] j = some (.ok (.bool (oauth mode)),k))
    (rep : represents ⟨locals,k⟩ key cache)
    (aligned : Translation.same ir (DefinedField.cache key rhs) = true)
    (dispatch : ∀ v post, Allows w (fuel+3) ir
       ⟨locals,k⟩ (.normal v) post → w.send e w.self [] k = some (.ok v,post.heap))
    (admin : ∀ t, cache = some (some t) →
       ∃ r u, w.send f (.obj t) [] k = some (.ok (.bool r),u)) :
    ∃ r post, (eval w (n+7) tree).run s = (.ok (.bool r),post) := by
  rw [(Translation.exactTree _ _).mp aligned] at dispatch
  refine guarded (db:=none) ok state first test second test₂ ?_
  intro auth t ht
  obtain ⟨v,hv⟩ := stable state auth
  rw [hv] at ht rep
  change some v = some t at ht
  cases ht
  exact ⟨k,dispatch _ _ (cached rep),admin _ hv⟩

#print axioms fill
#print axioms linked
end CacheGuard

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let pairs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List (Expr × Expr)))
  IO.println (Lean.toJson (pairs.map fun (ir,rhs) =>
    Translation.same ir (DefinedField.cache "@access_token_by_header" rhs))).compress
