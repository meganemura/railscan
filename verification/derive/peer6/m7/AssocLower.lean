import AssocChain
namespace AssocLower
open AssocChain

-- Source fragment after name resolution and effect checks.
inductive Raw where
  | leaf (key : String)
  | ternary (yes no : Raw)
  | both (first next : Raw)
  | optional (owner : String) (receiver result : Raw)
  | send (owner : String) (receiver result : Raw)
  | assign (rhs : Raw)
  | safeTap (receiver : Raw)
  | savedLocal (initial : Raw)
  deriving Lean.FromJson, Lean.ToJson

def lower : Raw → Expr
  | .leaf k => .source k
  | .ternary a b | .both a b => .branch (lower a) (lower b)
  | .optional c r b => .safe c (lower r) (lower b)
  | .send c r b => .strict c (lower r) (lower b)
  | .assign r => lower r
  | .safeTap r => .tap (lower r)
  | .savedLocal r => .cleanup (lower r)

def truth : Value → Bool
  | .nil | .flag false => false
  | _ => true

-- States are explicit. Side effects may change the state across every
-- call. The saved local is inaccessible to the intervening operations.
inductive Run (read : S → String → Value → S → Prop) : S → Raw → Value → S → Prop
  | leaf : read s k v t → Run read s (.leaf k) v t
  | yes : Run read mid a v t → Run read s (.ternary a b) v t
  | no : Run read mid b v t → Run read s (.ternary a b) v t
  | stop : Run read s a u t → truth u = false → Run read s (.both a b) u t
  | next : Run read s a u mid → truth u = true → Run read mid b v t → Run read s (.both a b) v t
  | skip : Run read s r .nil t → Run read s (.optional c r b) .nil t
  | optional : Run read s r (.obj c i) mid → Run read mid b v t → Run read s (.optional c r b) v t
  | send : Run read s r (.obj c i) mid → Run read mid b v t → Run read s (.send c r b) v t
  | assign : Run read s rhs v mid → Run read s (.assign rhs) v t
  | nilTap : Run read s r .nil t → Run read s (.safeTap r) .nil t
  | tap : Run read s r (.obj c i) mid → Run read s (.safeTap r) (.obj c i) t
  | saved : Run read s r v mid → Run read s (.savedLocal r) v t

variable {S : Type} {read : S → String → Value → S → Prop}
theorem simulate (r : Run read s e v t) :
    Eval (fun k x => ∃ s t, read s k x t) (lower e) v := by
  induction r with
  | leaf h => exact .read ⟨_,_,h⟩
  | yes _ ih | stop _ _ ih => exact .left ih
  | no _ ih | next _ _ _ _ ih => exact .right ih
  | skip _ ih => exact .skip ih
  | optional _ _ a b => exact .send a b
  | send _ _ a b => exact .strict a b
  | assign _ ih => exact ih
  | nilTap _ ih | tap _ ih => exact .tap ih
  | saved _ ih => exact .cleanup ih

#print axioms simulate
theorem resultBound (env : ∀ s k v t ty, a k = some ty → read s k v t → fits ty v)
    (run : Run read s raw v t) (ok : infer a (lower raw) = some ty) : fits ty v := by
  apply sound _ (simulate run) ty ok
  rintro k x u h ⟨s,t,r⟩
  exact env s k x t u h r

#print axioms resultBound
end AssocLower
open AssocLower AssocChain
deriving instance DecidableEq for AssocChain.Expr
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let rs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_raw.json")) >>= Lean.fromJson? (α := List (Nat × Raw)))
  let trees := rs.map fun (i,r) => (i,lower r)
  unless trees == templates do throw (IO.userError "translation")
  let mut rows := #[]
  for (i,e) in trees do
    let some t := infer baseline e | throw (IO.userError "untyped")
    rows := rows.push (i,render t)
  IO.FS.writeFile (dir ++ "assoc_recomputed.json") (Lean.toJson rows).compress
