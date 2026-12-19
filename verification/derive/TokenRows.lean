import Lean.Data.Json
namespace TokenRows

structure Comment where
  id : Int
structure Tokens where
  comment : Comment
  terms : List String
structure Doc where
  comment : Comment
  bad : Bool
  terms : List String

def tokenize (index : Int → List String) (cs : List Comment) : List Tokens :=
  cs.map fun c => ⟨c,index c.id⟩

def build (bad : Int → Bool) (ts : List Tokens) : List Doc :=
  ts.map fun t => ⟨t.comment,bad t.comment.id,t.terms.eraseDups⟩

theorem trace (idx : Int → List String) (bad : Int → Bool) (cs : List Comment) :
    (build bad (tokenize idx cs)).map Doc.comment = cs := by
  induction cs <;> simp_all [build,tokenize]

theorem origin {idx bad cs d} (h : d ∈ build bad (tokenize idx cs)) :
    d.comment ∈ cs ∧ d.bad = bad d.comment.id ∧
      (∀ t, t ∈ d.terms ↔ t ∈ idx d.comment.id) := by
  simp [build,tokenize] at h
  obtain ⟨c,hc,rfl⟩ := h
  simp [hc]

-- A receiver can keep the old cached row or replace it. On every normal
-- path the test of membership change is Boolean, even for no previous row.
def changed (old : Option Doc) (fresh : Doc) : Bool :=
  let prev := old.map Doc.bad |>.getD false
  prev != fresh.bad || (fresh.bad && (old.map Doc.terms != some fresh.terms))

theorem missing (d : Doc) : changed none d = d.bad := by
  cases d with | mk c b ts => cases b <;> rfl

def signatures : List (Nat × List String) :=
  let cs := "::Array[::Comment] | ::ActiveRecord::Relation"
  let ws := "::Hash[::String, ::Float]"
  let terms := "::Array[::String]"
  let upsert := "::ActiveRecord::Result | nil"
  [(490,[cs,"::Array[::Comment::Tokens]"]),
   (487,["::Array[::String]"]),(488,["::Integer"]),
   (632,["::Integer"]),(633,["nil"]),
   (638,[cs,"::Set[::Integer] | ::Array[::Integer]",ws,"::Array[::HotspotDoc]"]),
   (640,["::Comment","bool"]),(642,[ws,"::HotspotDoc"]),
   (654,[terms,upsert]),(656,[terms,"::Integer"]),
   (658,["::Hash[::String, ::Integer]",upsert])]
end TokenRows
#print axioms TokenRows.trace
#print axioms TokenRows.origin
#print axioms TokenRows.missing
def main : IO Unit := IO.println (Lean.toJson TokenRows.signatures).compress
