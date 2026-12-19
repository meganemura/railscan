# Conditional setter projection

After extended_cuts.md, from the root with the same output directory:

    ruby "$d/bounded_writer.rb" "$o"
    lean --run "$d/BoundedWriter.lean" "$o/bounded.json"
    rbs -I "$o/bounded.rbs" validate

    b789c895c2f9c4d47476981e4a809b33313bb571345b254ca3af744b7aa59e41  bounded.json
    e338aba93d63b8b435d266d8fd608329f340ef4516e8c7a6b3662ecede0d9753  bounded.rbs

Of 21 attr_accessor fields, 18 have conditional reader contracts. Append
one writer for each, preserving the 68 prior declarations and all overloads.
For example Story#previewing= has [X < (true | nil)] (X) -> X.
A direct normal call must return the same input and update just that cell.
This assumes ordinary public Module#attr_accessor dispatch, stable receiver
identity and independent slots. A frozen receiver may raise. Aliased mutable
payloads must retain their interpretation or the affected contracts expire.

BoundedWriter.preserves proves the result and preserves all reader predicates
at a valid initial state under a subtype bound. necessary shows why widening
the accepted inputs beyond the reader would break it. This is a maximal
bound for those predicates alone. It does not prove that all callers satisfy
the bound, that unrelated invariants survive, or that RBS is faithfully
decoded. The snapshot, model dispatch and binding of names to actual cells
remain assumptions. Revoke the pair on method or type drift. No primary
slot gains or refactoring clearance. No reader claim for the three omissions.
