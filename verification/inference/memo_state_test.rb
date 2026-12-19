require_relative "memo_state"
normal = %i[read publish other reset]
paths = MemoState.explore(normal)
raise unless paths.size==4 && paths[[:selected,:object]]==[:read,:publish]
raise if paths.any? { |(tag,cell),_| tag==:selected && cell!=:object }
raise unless MemoState.explore(normal+[:evict])[[:selected,:empty]]==[:read,:publish,:evict,:read]
raise unless MemoState.explore(normal+[:unconditional])[[:selected,:empty]]==[:read,:unconditional]
