import ConcernHosts
namespace ConcernCut
open ConcernHosts
structure Evidence where
  host : Host
  schema : Bool
  binding : Bool
  callback : Bool
  snapshot : Bool

def cut (e : Evidence) : Option Phase :=
  if !e.schema || !e.binding then none
  else if e.snapshot then some .persisted
  else if e.callback && e.host.field == "token" then some .initialized
  else some .openState

def proposal (e : Evidence) := (cut e).map (emit e.host)

theorem reasons (ok : proposal e = some ty) :
    e.schema = true ∧ e.binding = true ∧
    ∃ p, cut e = some p ∧ ∀ v, Read e.host p v → denotes ty v := by
  unfold proposal at ok
  obtain ⟨p,h,rfl⟩ := Option.map_eq_some_iff.mp ok
  have evidence : e.schema = true ∧ e.binding = true := by
    unfold cut at h
    split at h <;> simp_all
  exact ⟨evidence.1,evidence.2,p,h,fun _ r => normal r⟩

theorem hardened (ok : proposal e = some "::String") :
    (e.snapshot = true ∧ e.host.required = true) ∨
    (e.callback = true ∧ e.host.field = "token") := by
  unfold proposal cut at ok
  split at ok
  · contradiction
  · split at ok
    · simp [emit,strong] at ok
      exact .inl ⟨by assumption,ok⟩
    · split at ok
      · exact .inr (by simp_all)
      · simp [emit,strong] at ok

def shared (es : List Evidence) :=
  (es.map fun e => e.host.owner) == ["User","Username"] && es.all (fun e => e.host.field == "username" && (proposal e).isSome)

theorem revoked (bad : x ∈ es) (missing : proposal x = none) :
    shared es = false := by
  cases eq : shared es with
  | false => rfl
  | true =>
    have h := List.all_eq_true.mp (Bool.and_eq_true_iff.mp eq).2 x bad
    simp [missing] at h
#print axioms reasons
#print axioms hardened
#print axioms revoked
end ConcernCut

namespace ConcernCut
def delegate (es : List Evidence) :=
  es.any fun e => e.host.owner == "User" && e.host.field == "username" && (proposal e).isSome

theorem upstream (ok : delegate es = true) :
    ∃ e ∈ es, e.host.owner = "User" ∧ e.host.field = "username" ∧
      e.schema = true ∧ e.binding = true := by
  obtain ⟨e,mem,h⟩ := List.any_eq_true.mp ok
  simp at h
  obtain ⟨t,eq⟩ := Option.isSome_iff_exists.mp h.2
  have support := reasons eq
  exact ⟨e,mem,h.1.1,h.1.2,support.1,support.2.1⟩
#print axioms upstream
end ConcernCut

open ConcernCut ConcernHosts
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let hs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "hosts.json")) >>= Lean.fromJson? (α := List Host))
  unless hs.length == 21 do throw (IO.userError "hosts")
  for (lost,i) in hs.zipIdx do
    let es := hs.map fun h => Evidence.mk h true (h != lost) true false
    let users := es.filter (fun e => e.host.field == "username")
    unless shared users == (lost.field != "username") &&
        delegate es == !(lost.field == "username" && lost.owner == "User") do throw (IO.userError "dependencies")
    let mut text := ""
    for e in es do
      if let some ty := proposal e then
        text := text ++ s!"class ::{e.host.owner}\n  def {e.host.field}: () -> {ty}\nend\n"
      let weak := {e with binding := true, callback := false}
      unless proposal weak == some "::String?" && (proposal {e with schema := false}).isNone do
        throw (IO.userError "weak")
    if delegate es then text := text ++ "class ::ModNote\n  def username: () -> ::String?\nend\n"
    IO.FS.writeFile (dir ++ s!"lost{i}.rbs") text
