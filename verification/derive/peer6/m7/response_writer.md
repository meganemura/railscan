# Response requirements and literal overloads

After writer_frame.md using Steep 2.1.0 and RBS 4.3.0:

    ruby "$d/response_writer.rb" "$o"
    lean "$d/ResponseWriter.lean"
    ruby "$d/literal_overload.rb" "$o"

    7fcf72452ddd14f35f5192fe6bd980ac4d94d7c069d3219eb896add537ed6655  response.json
    776a799cc08959237963acd2e96851b09edfe6c74e3525f84093d2e7fb1cd903  response.rbs
    a327ef2a53ec796f85700e9c820fd7ba8bb1d44ca398a116ec4016874d6f72e7  literal/sig/response.rbs

Five direct receiver sites in Story yield two protocol operations besides
ordinary truth and nil tests. Assume stable dispatch, ordinary injection,
and separate evidence of conformity for fetched values at use. Theorems
cover only normal body and header results. A missing method may raise and
satisfy the abstract predicate vacuously. Structural method availability
is required additionally. No theorem verifies the external response,
dynamic updates, source extraction or checker. Drop this contract if an
unmodeled mutation can affect a consumer. Conditional 23/23 macro writers,
92 application members (one prior Tag reader reused), two auxiliary
interface members excluded. No change to primary counts.

Synthetic calls against all 94 members yield 11 diagnostics (seven intended,
four spurious). Retaining all overloads and adding literal cases at four
sites leaves exactly the seven intended diagnostics. LiteralOverload.redundant
proves semantic redundancy given membership in the bound and quantification
over all predicates. No general theorem about checker behavior.
