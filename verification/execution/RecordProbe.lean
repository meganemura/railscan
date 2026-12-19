import RecordHeap
open Body RecordHeap Lean

structure Sample where
  nn : Bool
  initial : Option String
  site : String
  body : Body.Expr
  deriving FromJson

def observe (q : Sample) (h : Heap) : Except String Json := do
  let (o,_) := Body.run (reader 0 h q.site) 4 q.body {}
  let .normal v := o | throw "unresolved reader"
  return toJson (v,(h.objects 0).persisted)

def scenario (q : Sample) : Except String Json := do
  let s : Schema := ⟨q.nn,q.initial⟩
  let h : Heap := ⟨fun _ => none,fun _ => fresh s⟩
  let blank := put h 0 (assign (h.objects 0) none)
  let (okNew,inserted) := save s 0 blank
  let seeded := put h 0 (assign (h.objects 0) (some "seed"))
  let (true,saved) := save s 0 seeded | throw "seed"
  let some fetched := find 0 saved | throw "missing"
  let changed := put fetched 0 (assign (fetched.objects 0) none)
  let (okUpdate,updated) := save s 0 changed
  let some reloaded := find 0 updated | throw "lost"
  let rows ← [h,blank,inserted,saved,fetched,changed,updated,reloaded].mapM (observe q)
  return Json.mkObj [("states",toJson rows),("writes",toJson [okNew,okUpdate])]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let sample ← IO.ofExcept (Json.parse line >>= fromJson? (α := Sample))
    IO.println (← IO.ofExcept (scenario sample)).compress
