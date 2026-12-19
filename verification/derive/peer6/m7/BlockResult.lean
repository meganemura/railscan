import HelperBindCore
namespace BlockResult

structure Copy where
  source : ViewYield.Evidence
  line : String
  deriving Lean.FromJson

def render (c : Copy) (args : List String) (result : String) :=
  c.source.lhs ++ " ?{ (" ++ String.intercalate ", " args ++ ") -> " ++ result ++ " } -> " ++ c.source.rhs

structure Tail where
  site : HelperBind.Packet
  setter : Bool
  plain : Bool
  literal : Bool
  child : Option HelperBind.Packet
  decoded : String
  copies : List Copy
  deriving Lean.FromJson

def linked (t : Tail) :=
  !t.copies.isEmpty && t.copies.all fun c =>
    ViewYield.check c.source && c.source.arguments == t.site.yieldSite.arguments &&
    c.source.rhs == t.site.yieldSite.rhs &&
    c.source.lhs.startsWith ("def " ++ t.site.name ++ ": ") &&
    c.line == render c t.site.yieldSite.arguments t.decoded

def check (t : Tail) :=
  linked t &&
  HelperBind.check t.site && t.setter && t.plain && t.decoded == "::String" &&
  match t.child with
  | none => t.literal
  | some q => !t.literal && HelperBind.check q && q.yieldSite.rhs == t.decoded

theorem reprint {t c args} (ok : check t = true) (member : c ∈ t.copies)
    (emit : ViewYield.Emit t.site.yieldSite.path args) :
    c.line = render c args t.decoded ∧ c.source.newLine = ViewYield.render c.source args := by
  simp only [check,Bool.and_eq_true] at ok
  have links := ok.1.1.1.1.1
  have site := ok.1.1.1.1.2
  simp only [linked,Bool.and_eq_true,List.all_eq_true,beq_iff_eq] at links
  obtain ⟨⟨⟨⟨copy,eq⟩,_⟩,_⟩,line⟩ := links.2 c member
  simp only [HelperBind.check,Bool.and_eq_true] at site
  have y := site.1.1.1.1.1.2
  simp only [ViewYield.check,Bool.and_eq_true,beq_iff_eq] at y copy
  rw [ViewYield.exactArgs y.1.1 emit]
  exact ⟨line,eq ▸ copy.2⟩

#print axioms reprint
variable {V S : Type}
-- Normal evaluation of a sequence ending in an attribute assignment.
-- The prefix and writer may both change state. A next can bypass the tail.
inductive Run (pre : S → S → Prop) (rhs : S → V → S → Prop)
    (write : S → V → V → S → Prop) (t : Tail) : S → V → S → Prop where
  | assign : pre a b → rhs b x c → write c x ignored d → Run pre rhs write t a x d
  | escape : t.plain = false → Run pre rhs write t a x d
  | call : t.setter = false → pre a b → rhs b x c → write c x y d →
      Run pre rhs write t a y d

theorem result {t : Tail} {pre rhs write} {a b : S} {x : V}
    (ok : check t = true) (r : Run pre rhs write t a x b)
    (has : V → String → Prop)
    (freeze : t.child = none → t.literal = true →
      ∀ s w z, rhs s w z → has w "::String")
    (nested : ∀ q, t.child = some q → HelperBind.check q = true →
      ∀ s w z, rhs s w z → has w q.yieldSite.rhs) :
    has x t.decoded := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  obtain ⟨⟨⟨⟨⟨_,_⟩,setter⟩,plain⟩,ty⟩,tail⟩ := ok
  cases r with
  | escape h => simp [plain] at h
  | call h _ _ _ => simp [setter] at h
  | assign _ e _ =>
    cases h : t.child with
    | none =>
      simp only [h] at tail
      rw [ty]
      exact freeze h tail _ _ _ e
    | some q =>
      simp only [h,Bool.and_eq_true,beq_iff_eq] at tail
      rw [← tail.2]
      exact nested q h tail.1.2 _ _ _ e

def group (ts : List Tail) := !ts.isEmpty && ts.all check
theorem covered {ts : List Tail} {t} (ok : group ts = true) (included : t ∈ ts) :
    check t = true := by
  simp only [group,Bool.and_eq_true,List.all_eq_true] at ok
  exact ok.2 t included

#print axioms result
#print axioms covered
end BlockResult
open Lean BlockResult
def main (args : List String) : IO Unit := do
  let .ok gs := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List (List Tail))
    | throw (IO.userError "invalid groups")
  IO.println (toJson (gs.map group)).compress
