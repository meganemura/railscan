import BreakWrite
open Body BreakWrite BreakUse EachFirst
namespace BreakJoin

def collect (a : Atom) (paths : List (List Op)) : Option (List Atom) :=
  paths.mapM (fun ops => ops.foldl after (some a))

theorem accounted (ok : collect a paths = some ts) (mem : ops ∈ paths) :
    ∃ b ∈ ts, ops.foldl after (some a) = some b := by
  induction paths generalizing ts with
  | nil => contradiction
  | cons x xs ih =>
    change ((x::xs).mapM _) = _ at ok
    rw [List.mapM_cons] at ok
    cases h : x.foldl after (some a) with
    | none => simp [h] at ok
    | some b =>
      cases hs : collect a xs with
      | none => unfold collect at hs; simp [h,hs] at ok
      | some bs =>
        unfold collect at hs
        simp [h,hs] at ok
        subst ts
        rcases List.mem_cons.mp mem with rfl | r
        · exact ⟨b,.head _,h⟩
        · obtain ⟨y,m,f⟩ := ih hs r
          exact ⟨y,.tail _ m,f⟩

theorem sound {w : World} (permit : w.permits "array" (.array (x::xs)) = true)
    (first : (stop w a (x::xs)).run s = (.ok v,u))
    (cover : ops ∈ paths)
    (writes : Effects ops (write u.heap "@saved" v) finalHeap)
    (ok : collect a paths = some ts) :
    ∃ b ∈ ts, Matches (label b) (read finalHeap "@saved") := by
  obtain ⟨b,h,k⟩ := accounted ok cover
  exact ⟨b,h,reread permit first writes k⟩

theorem withdraw (mem : ops ∈ paths) (lost : ops.foldl after (some a) = none) :
    collect a paths = none := by
  cases h : collect a paths with
  | none => rfl
  | some ts =>
    obtain ⟨b,_,k⟩ := accounted h mem
    rw [lost] at k
    contradiction

#print axioms sound
#print axioms withdraw
end BreakJoin

namespace BreakJoin
example : collect .text [[.opaque,.store "@saved" .number],[]] =
    some [.number,.text] := by rfl
example : collect .text [[.opaque,.store "@other" .number],[]] = none := by rfl
example : collect .text [[.opaque,.store "@saved" .absent],
    [.opaque,.store "@saved" .falseValue]] = some [.absent,.falseValue] := by rfl
end BreakJoin
