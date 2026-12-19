import LbReaders
namespace ReaderRoots
open LbReaders

-- Fact identifiers address a separate source manifest. No historical slot reads.
inductive Rule where
  | text | missing | user | count | zero | duration | clock | cls (owner : String)
  deriving Lean.FromJson
def tags : Rule → List String
  | .text => ["::String"]
  | .missing => ["nil"]
  | .user => ["::User"]
  | .count | .zero => ["::Integer"]
  | .duration => ["::ActiveSupport::Duration"]
  | .clock => ["::Time","::ActiveSupport::TimeWithZone"]
  | .cls n => ["singleton(" ++ n ++ ")"]

inductive Term where
  | fact (key : String) (rule : Rule)
  | gate (key : String) (child : Term)
  | join (left right : Term)
  deriving Lean.FromJson

def support : Term → List String
  | .fact k _ => [k]
  | .gate k x => k :: support x
  | .join x y => support x ++ support y

def infer : Term → List String
  | .fact _ r => tags r
  | .gate _ x => infer x
  | .join x y => infer x ++ infer y

def check (live : String → Bool) : Term → Option (List String)
  | .fact k r => if live k then some (tags r) else none
  | .gate k x => if live k then check live x else none
  | .join x y => do return (← check live x) ++ (← check live y)

theorem exactSupport (live : String → Bool) (t : Term) :
    check live t = if (support t).all live then some (infer t) else none := by
  induction t with
  | fact k r => simp [check,support,infer]
  | gate k x ih => cases h : live k <;> simp [check,support,infer,h,ih]
  | join x y l r =>
    cases a : (support x).all live <;> cases b : (support y).all live <;>
      simp [check,support,infer,l,r,a,b]

theorem cut (m : k ∈ support t) (lost : live k = false) : check live t = none := by
  rw [exactSupport]
  split
  · next h => exact absurd (List.all_eq_true.mp h k m) (by simp [lost])
  · rfl

inductive Normal : Term → String → Prop where
  | fact : v ∈ tags r → Normal (.fact k r) v
  | gate : Normal x v → Normal (.gate k x) v
  | left : Normal x v → Normal (.join x y) v
  | right : Normal y v → Normal (.join x y) v

theorem branch (run : Normal t v) : v ∈ infer t := by
  induction run <;> simp_all [infer]

theorem inclusion (run : Normal t v) (ok : check live t = some ts) : v ∈ ts := by
  rw [exactSupport] at ok
  split at ok
  · replace ok := Option.some.inj ok
    subst ts
    exact branch run
  · contradiction

#print axioms cut
#print axioms inclusion
end ReaderRoots

open ReaderRoots LbReaders
structure Root where
  index : Nat
  term : Term
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let roots ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "roots.json")) >>= Lean.fromJson? (α := List Root))
  let keys ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "live.json")) >>= Lean.fromJson? (α := List String))
  unless roots.map Root.index == [346,566,600,601,717,824,826,846,850,853] do throw (IO.userError "roots")
  for i in [:keys.length+1] do
    let mut slots : Slots := Array.replicate 1143 none
    for r in roots do
      let live := fun k => keys.contains k && keys[i]? != some k
      if let some raw := check live r.term then
        let ts := raw.eraseDups
        let ty := if ts == ["::String","nil"] && r.index == 717 then "::String?"
          else String.intercalate " | " ts
        slots := slots.setIfInBounds r.index (some ty)
    IO.FS.writeFile (dir ++ s!"roots{i}.json") (Lean.toJson slots).compress
    let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "parser.json")) >>= Lean.fromJson? (α := List Field))
    let mut text := ""
    for o in (fields.map Field.owner).eraseDups do
      let mut lines := ""
      for f in fields.filter (·.owner == o) do
        if let some ts := derive true slots ⟨false,true,false⟩ f then
          lines := lines ++ "  def " ++ f.name ++ ": () -> (" ++ String.intercalate " | " ts ++ ")\n"
      if !lines.isEmpty then text := text ++ "class " ++ o ++ "\n" ++ lines ++ "end\n"
    IO.FS.writeFile (dir ++ s!"roots{i}.rbs") text

namespace ReaderRoots
theorem blocks (mem : w ∈ f.writes) (idx : w.index = some i)
    (kind : w.kind = "arg" ∨ w.kind = "call" ∨ w.kind = "classInput")
    (link : slots[i]? = some (Option.map encode (check live t)))
    (supporting : k ∈ support t) (lost : live k = false) :
    derive closed slots env f = none := by
  rw [cut supporting lost] at link
  cases h : derive closed slots env f with
  | none => rfl
  | some ts =>
    obtain ⟨_,eq,_⟩ := emitted h
    obtain ⟨_,_,p⟩ := hasPayload eq mem
    rcases kind with h|h|h <;> simp [payload,h,idx,link] at p
#print axioms blocks
end ReaderRoots
