import Body
open Body
namespace IndependentRaw

def slots := [Expr.node "localSlot" "raw" [],.node "localSlot" "account_entries" []]

def bound (s : State) (raw db : V) :=
  {s with locals := write (write s.locals "raw" raw) "account_entries" db}

theorem unpacked (permit : w.permits ("slots:" ++ site) w.self = true) :
    (unpack w site slots (.array [raw,db])).run s = (.ok (.array [raw,db]),bound s raw db) := by
  simp [unpack,permit]
  rfl

theorem first (s : State) (raw db : V) : read (bound s raw db).locals "raw" = raw := rfl

theorem nextCall (permit : w.permits ("slots:" ++ site) w.self = true)
    (p : V → Prop) (src : p raw)
    (run : (unpack w site slots (.array [raw,db])).run s = (.ok v,t)) :
    p (read t.locals "raw") := by
  rw [unpacked permit] at run
  cases run
  exact src

theorem independent (s : State) (raw db other : V) :
    read (bound s raw db).locals "raw" = read (bound s raw other).locals "raw" := rfl

-- The positional premise is essential.
example (s : State) :
    read (bound s (.num 1) .null).locals "raw" ≠ read (bound s .null (.num 1)).locals "raw" := by
  rw [first,first]; intro h; cases h
#print axioms nextCall
end IndependentRaw
