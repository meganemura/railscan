import JsonInit
namespace JsonUpdate
open Body JsonLife JsonFrame

-- Three progressively weaker contracts. Keep the original code only
-- when requested. An optional key models removal by compact.
structure Policy where
  fixedCode : Option String
  required : Bool

def Code (p : Policy) (v : V) :=
  ∃ c, v = .sym c ∧ ∀ orig, p.fixedCode = some orig → c = orig

def Desc (p : Policy) (v : V) :=
  (∃ d, v = .str d) ∨ (p.required = false ∧ v = .null)

def Good (p : Policy) (k : Keys) (h : Body.Map) :=
  Code p (Body.read h k.code) ∧ Desc p (Body.read h k.desc)

def Permit (p : Policy) (k : Keys) (key : String) (v : V) :=
  (key = k.code → Code p v) ∧ (key = k.desc → Desc p v)

theorem update {p k h key v} (before : Good p k h) :
    Good p k (write h key v) ↔ Permit p k key v := by
  constructor
  · intro g
    constructor
    · intro eq
      subst key
      simpa [Body.read,write] using g.1
    · intro eq
      subst key
      simpa [Body.read,write] using g.2
  · intro ok
    constructor
    · by_cases eq : key = k.code
      · subst key; simpa [Body.read,write] using ok.1 rfl
      · rw [other eq]; exact before.1
    · by_cases eq : key = k.desc
      · subst key; simpa [Body.read,write] using ok.2 rfl
      · rw [other eq]; exact before.2

inductive Trace (p : Policy) (k : Keys) : Body.Map → Body.Map → Prop where
  | stop : Trace p k h h
  | next : Trace p k h u → Permit p k key v → Trace p k h (write u key v)

theorem keep {p k h u} (before : Good p k h) (tr : Trace p k h u) : Good p k u := by
  induction tr with
  | stop => exact before
  | next _ ok ih => exact (update ih).mpr ok

def Result (p : Policy) (v : Val) :=
  Bound v ∧ ∃ c d, v = .record (.str c) d ∧
    (∀ orig, p.fixedCode = some orig → c = orig) ∧
    (p.required = true → ∃ text, d = some (.str text))

theorem serialize {p k h u args r}
    (before : Good p k h) (tr : Trace p k h u)
    (run : RestFrame.Run Step Done args (start k u) r) :
    Result p r := by
  obtain ⟨⟨c,hc,orig⟩,hd⟩ := keep before tr
  unfold start at run
  rw [hc] at run
  cases run with
  | finish e => cases e
  | more e run =>
    cases e
    cases run with
    | more e => cases e
    | finish e =>
      cases e
      rcases hd with ⟨d,eq⟩ | ⟨opt,eq⟩
      · rw [eq]
        exact ⟨.present,c,_,rfl,orig,fun _ => ⟨d,rfl⟩⟩
      · rw [eq]
        exact ⟨.missing,c,_,rfl,orig,fun h => by simp [opt] at h⟩

#print axioms update
#print axioms serialize
end JsonUpdate

namespace JsonUpdate
open Body JsonLife JsonFrame
-- Most recent write first. Only valid when no earlier read escapes.
def replay (h : Body.Map) : Body.Map → Body.Map
  | [] => h
  | (key,v)::ws => write (replay h ws) key v

def latest (h ws : Body.Map) (key : String) :=
  (ws.lookup key).getD (Body.read h key)

theorem lastWrite (h ws : Body.Map) (key : String) :
    Body.read (replay h ws) key = latest h ws key := by
  induction ws with
  | nil => rfl
  | cons pair ws ih =>
    obtain ⟨name,v⟩ := pair
    by_cases eq : name = key
    · subst name; simp [replay,latest,Body.read,write]
    · have ne := beq_eq_false_iff_ne.mpr (Ne.symm eq)
      rw [replay,other eq,ih]
      simp [latest,List.lookup,ne]

def Snapshot (p : Policy) (k : Keys) (h ws : Body.Map) :=
  Code p (latest h ws k.code) ∧ Desc p (latest h ws k.desc)

theorem exactSnapshot {p k h ws} :
    Good p k (replay h ws) ↔ Snapshot p k h ws := by
  simp only [Good,lastWrite,Snapshot]

theorem atRead {p k h ws args r}
    (checked : Snapshot p k h ws)
    (run : RestFrame.Run Step Done args (start k (replay h ws)) r) :
    Result p r := serialize (exactSnapshot.mpr checked) .stop run

def fields : Keys := ⟨"code","description",by decide⟩

-- A later overwrite rescues the final read only.
example : Snapshot ⟨some "e",true⟩ fields (init fields [] "e" "d")
    [("description",.str "new"),("description",.bool false)] := by
  exact ⟨⟨"e",rfl,by simp⟩,.inl ⟨"new",rfl⟩⟩

example : ¬ Snapshot ⟨none,false⟩ fields (init fields [] "e" "d")
    [("description",.bool false)] := by
  intro h
  have bad : Desc ⟨none,false⟩ (.bool false) := h.2
  simp [Desc] at bad

#print axioms atRead
end JsonUpdate

namespace JsonUpdate
open Body JsonLife JsonFrame
-- Code and description are evaluated at distinct times. The code is
-- already captured when effects of conversion complete.
inductive Split (k : Keys) (convert : V → Body.Map → Val → Body.Map → Prop)
    (h : Body.Map) : Val → Body.Map → Prop where
  | done : convert (Body.read h k.code) h v u →
    Split k convert h (.record v (compact (liftVal (Body.read u k.desc)))) u

theorem separateReads {p k h pre post convert r}
    (hc : Code p (latest h pre k.code))
    (hd : Desc p (latest (replay h pre) post k.desc))
    (standard : ∀ c m v n, convert (.sym c) m v n → v = Val.str c)
    (normal : Split k convert (replay h pre) r (replay (replay h pre) post)) :
    Result p r := by
  obtain ⟨c,e,orig⟩ := hc
  cases normal with
  | done call =>
    rw [lastWrite,e] at call
    rw [standard _ _ _ _ call,lastWrite]
    rcases hd with ⟨d,eq⟩ | ⟨opt,eq⟩
    · rw [eq]; exact ⟨.present,c,_,rfl,orig,fun _ => ⟨d,rfl⟩⟩
    · rw [eq]; exact ⟨.missing,c,_,rfl,orig,fun x => by simp [opt] at x⟩

#print axioms separateReads
end JsonUpdate

namespace JsonUpdate
open Body JsonLife

def permitCode (p : Policy) : V → Bool
  | .sym c => p.fixedCode.all (· == c)
  | _ => false

def permitDesc (p : Policy) : V → Bool
  | .null => !p.required
  | .str _ => true
  | _ => false

theorem checkCode (p : Policy) (v : V) : permitCode p v = true ↔ Code p v := by
  obtain ⟨o,r⟩ := p
  cases v <;> cases o <;> simp [permitCode, Code]
  exact eq_comm

theorem checkDesc (p : Policy) (v : V) : permitDesc p v = true ↔ Desc p v := by
  cases v <;> simp [permitDesc, Desc]

def verify (p : Policy) (k : Keys) (h pre post : Body.Map) :=
  permitCode p (latest h pre k.code) &&
  permitDesc p (latest (replay h pre) post k.desc)

theorem checked {p k h pre post convert r}
    (ok : verify p k h pre post = true)
    (standard : ∀ c m v n, convert (.sym c) m v n → v = JsonFrame.Val.str c)
    (normal : Split k convert (replay h pre) r (replay (replay h pre) post)) :
    Result p r := by
  simp only [verify, Bool.and_eq_true, checkCode, checkDesc] at ok
  exact separateReads ok.1 ok.2 standard normal
#print axioms checked
end JsonUpdate

namespace JsonUpdate
open Body JsonLife JsonFrame

-- The final heap alone can be misleading: conversion may rewrite the
-- code after its original value has already been captured.
def resetCode (x : V) (h : Body.Map) (v : Val) (u : Body.Map) :=
  ∃ c, x = .sym c ∧ v = .str c ∧ u = write h fields.code (.sym "reset")

example : ∃ h u r,
    Good ⟨some "reset",true⟩ fields u ∧ Split fields resetCode h r u ∧
    ¬ Result ⟨some "reset",true⟩ r := by
  let h := init fields [] "old" "value"
  let u := write h fields.code (.sym "reset")
  have e : resetCode (Body.read h fields.code) h (.str "old") u :=
    ⟨"old",rfl,rfl,rfl⟩
  refine ⟨h,u,_,⟨⟨"reset",rfl,by simp⟩,.inl ⟨"value",rfl⟩⟩,.done e,?_⟩
  rintro ⟨_,c,d,eq,orig,_⟩
  cases eq
  have bad := orig "reset" rfl
  contradiction

-- The late code mutation does not invalidate the captured code.
example : verify ⟨some "old",true⟩ fields (init fields [] "old" "value") []
    [("code",.sym "reset")] = true := by decide
-- A late description mutation does affect the second read.
example : verify ⟨none,false⟩ fields (init fields [] "old" "value") []
    [("description",.bool false)] = false := by decide
end JsonUpdate
