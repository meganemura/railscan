import Lean
namespace AliasSnapshot

-- A definition token denotes one implementation, including its lookup context.
abbrev Table := String → Option Nat
inductive Edit where
  | install (name : String) (token : Nat)
  | copy (dst src : String)
  | erase (name : String)

def set (t : Table) (name : String) (value : Option Nat) : Table :=
  fun k => if k = name then value else t k

def edit (t : Table) : Edit → Table
  | .install k v => set t k (some v)
  | .copy dst src => set t dst (t src)
  | .erase k => set t k none

def changes (k : String) : Edit → Bool
  | .install dst _ | .copy dst _ | .erase dst => dst == k

theorem independent {es : List Edit} {t : Table} (stable : ∀ e ∈ es, changes k e = false) :
    es.foldl edit t k = t k := by
  induction es generalizing t with
  | nil => rfl
  | cons e es ih =>
    rw [List.foldl_cons,ih (fun x m => stable x (by simp [m]))]
    have diff := stable e (by simp)
    cases e <;> simp_all [edit,set,changes] <;> grind

theorem snapshot {es : List Edit} {t : Table} (atCopy : t src = some d)
    (stable : ∀ e ∈ es, changes dst e = false) :
    es.foldl edit (edit t (.copy dst src)) dst = some d := by
  rw [independent stable]
  simp [edit,set,atCopy]

variable {V : Type}
def evidence (runs : Nat → V → Prop) (cert : List Nat) (bound : V → Prop) :=
  ∀ d ∈ cert, ∀ v, runs d v → bound v

def checked (t : Table) (cert : List Nat) (name : String) :=
  (t name).any cert.contains

theorem normal (valid : evidence runs cert bound)
    (ok : checked t cert k = true) (lookup : t k = some d)
    (out : runs d v) : bound v := by
  simp [checked,lookup] at ok
  exact valid _ ok _ out

theorem afterCopy {es : List Edit} {t : Table} (valid : evidence runs cert bound)
    (atCopy : t src = some d) (known : d ∈ cert)
    (stable : ∀ e ∈ es, changes dst e = false)
    (lookup : es.foldl edit (edit t (.copy dst src)) dst = some u)
    (out : runs u v) : bound v := by
  rw [snapshot atCopy stable] at lookup
  cases lookup
  exact valid _ known _ out

#print axioms independent
#print axioms afterCopy
#print axioms normal
end AliasSnapshot

namespace AliasSnapshot
structure Site where
  owner : String
  method : String
  file : String
  sha : String
  offset : Nat
  line : Nat
  chain : List String
  deriving Lean.FromJson

structure Input where
  tables : List (List Nat)
  sites : List Site
  deriving Lean.FromJson

def src := "xml_http_request?"
def dst := "xhr?"
def base : Table := edit (edit (fun _ => none) (.install src 1)) (.copy dst src)
def runs : List (List Edit) :=
  [[],[.install src 2],[.install dst 2],[.install src 2,.copy dst src]]

def usable (t : Table) (s : Site) (resolved : Bool) :=
  resolved && s.chain.head? == some s.owner && s.chain.getLast? == some "ApplicationController" &&
  checked t [1] dst

theorem siteResult {boolValue : V → Prop} {execute : Nat → V → Prop}
    (api : ∀ v, execute 1 v → boolValue v)
    (ok : usable t s resolved = true) (lookup : t dst = some d) (ret : execute d v) :
    resolved = true ∧ boolValue v := by
  have h := Bool.and_eq_true_iff.mp ok
  have ready : resolved = true := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp h.1).1).1
  have found := h.2
  simp [checked,lookup] at found
  subst d
  exact ⟨ready, api _ ret⟩
#print axioms siteResult
end AliasSnapshot
open AliasSnapshot

def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let data ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "xhr.json")) >>= Lean.fromJson? (α := Input))
  let keys := data.sites.map fun s => (s.file,s.offset)
  unless keys.length == 10 && decide keys.Nodup && data.tables.length == runs.length do throw (IO.userError "inventory")
  for (ops,i) in runs.zipIdx do
    let t := ops.foldl edit base
    unless [t src,t dst] == (data.tables[i]!).map some do throw (IO.userError "binding")
    let mut text := ""
    for s in data.sites do
      if usable t s false then throw (IO.userError "receiver")
      if usable t s true then
        text := text ++ s!"{s.file}\t{s.offset}\t{s.method}\t() -> bool\n"
    IO.FS.writeFile (dir ++ s!"xhr{i}.tsv") text
