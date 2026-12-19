import MaskCore
open Saturation AliasMask
namespace SourceCut

abbrev Link := List String × List String
abbrev Edge := Nat × Nat × Nat

structure Report where
  path : String
  mode : Nat
  trace : List Nat
  counts : List Nat
  deriving Lean.FromJson
structure Inventory where
  before : List (List Bool)
  edges : List Edge
  reports : List Report
  deriving Lean.FromJson

def rules (links : List Link) (edges : List Edge) (path : String) (mode : Nat) :=
  (links.zipIdx.filterMap fun (link,i) =>
    if link.2.contains path then some (Rule.mk i [] true) else none) ++
  (edges.filterMap fun (i,j,m) => if m ≤ mode then some (Rule.mk i [j] true) else none)

theorem affected (ok : validate (rules links edges path mode) xs = true)
    (row : ((key,deps),i) ∈ links.zipIdx) (source : path ∈ deps) : i ∈ xs := by
  apply (traceExact ok).mpr
  intro P closed
  apply closed (.mk i [] true) _ rfl (by simp)
  apply List.mem_append_left
  apply List.mem_filterMap.mpr
  exact ⟨_,row,by simp [source]⟩

theorem inherited (ok : validate (rules links edges path mode) xs = true)
    (edge : (i,j,m) ∈ edges) (enabled : m ≤ mode) (retained : retain xs i prior = true) :
    j ∉ xs := by
  apply caller ok _ retained
  apply List.mem_append_right
  exact List.mem_filterMap.mpr ⟨_,edge,by simp [enabled]⟩

def check (links : List Link) (b : Inventory) (r : Report) :=
  validate (rules links b.edges r.path r.mode) r.trace &&
    counts (b.before.zipIdx.map fun (slots,i) => slots.map (retain r.trace i)) == r.counts

#print axioms affected
#print axioms inherited
end SourceCut
open SourceCut

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (links,_) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Link × Lean.Json))
  let input ← IO.FS.readFile args[1]!
  let b ← IO.ofExcept (Lean.Json.parse input >>= Lean.fromJson? (α := Inventory))
  let paths := (links.flatMap Prod.snd).eraseDups
  unless links.length == 613 && b.before.length == 613 && b.before.flatten.length == 943 &&
    counts b.before == [903,586,24,3] && paths.length == 120 &&
    b.reports.map (fun r => (r.path,r.mode)) == (paths.flatMap fun p => (List.range 4).map (p,·)) do
    throw (IO.userError "inventory")
  for r in b.reports do
    unless SourceCut.check links b r do throw (IO.userError r.path)
  IO.println b.reports.length
