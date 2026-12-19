import Lean.Data.Json
namespace Collections

-- The two sources of counts are an empty table and a finite list of
-- selected database keys. Missing keys have default zero in both cases.
def counts (keys : List Int) (k : Int) := keys.count k
theorem missing {xs : List Int} {k : Int} (h : k ∉ xs) : counts xs k = 0 := by
  simp [counts, List.count_eq_zero_of_not_mem h]

inductive Shape where
| linkArray | nilValue | histogram | integer | boolean | text
deriving DecidableEq
inductive Expr where
| base (dep : String) (s : Shape)
| call (dep : String) (x : Expr)
| optional (dep : String) (x : Expr)

inductive Returns : Expr → Shape → Prop
| leaf (k s) : Returns (.base k s) s
| forward {x s} (k) : Returns x s → Returns (.call k x) s
| normal {x s} (k) : Returns x s → Returns (.optional k x) s
| skipped (k x) : Returns (.optional k x) .nilValue

def infer (cut : List String) : Expr → Option (List Shape)
| .base k s => if cut.contains k then none else some [s]
| .call k x => if cut.contains k then none else infer cut x
| .optional k x => if cut.contains k then none else (infer cut x).map (Shape.nilValue :: ·)

theorem covers {cut x s ts} (h : Returns x s) (ok : infer cut x = some ts) : s ∈ ts := by
  induction h generalizing ts with
  | leaf => simp [infer] at ok; grind
  | forward _ _ ih => simp [infer] at ok; grind
  | normal _ _ ih => simp [infer] at ok; grind
  | skipped => simp [infer] at ok; grind

def rbs : Shape → String
| .linkArray => "::Array[::Link]"
| .nilValue => "nil"
| .histogram => "::Hash[::Integer, ::Integer]"
| .integer => "::Integer"
| .boolean => "bool"
| .text => "::String"

open Expr
def plans : List (Nat × Expr) :=
  let links := base "link_new" .linkArray
  let comment := call "scan_map_compact" links
  let story := call "concat" comment
  let save := fun x => optional "transaction" (call "each_identity" x)
  [(533,comment), (953,story),
   (693, save (call "comment_input" comment)), (695, save (call "story_input" story)),
   (534, optional "saved_change" (save (call "comment_input" comment))),
   (954, call "story_callback" (save (call "story_input" story))),
   (811, call "stories_input" (call "default_zero" (base "group_story_id" .histogram))),
   (812, base "delete_all" .integer), (819, call "save!" (base "update_column" .boolean)),
   (914, call "memo" (base "array_size" .integer)),
   (966, call "viewer" (base "array_join" .text)),
   (1089, call "ungrouped" (base "numeric_compare" .boolean))]

def deps : Expr → List String
| .base k _ => [k]
| .call k x | .optional k x => k :: deps x
end Collections
open Collections
#print axioms covers
#print axioms missing
def main (cut : List String) : IO Unit :=
  IO.println (Lean.toJson (plans.map fun (i,e) =>
    (i,deps e,(infer cut e).map fun (ts : List Shape) => ts.eraseDups.map rbs))).compress
