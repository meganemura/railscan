# Recovering guarded loop results at callers

    bash verification/derive/peer6/m7/loop_lookup.sh tmp/r91/lguard2

Rails 8.1.4.1. The five selected test framework callers produce:

    fc69b4d6e95b311a44020b4a446978346db71042a94add5b0824db51c01461d3  lookup.json
    5f4af4cc2743c5ed5cb132a63b6f5968c2adaa0aa61de18e1e71706e35fcf887  lookup.rbs
    38f6865e721ab6833c30d2e3fefaec8179618b19909ddee09adbfabdaa5b9879  lookup_parents.rbs

Three Class, one Class? and one Module? returns under a String input
contract. The namespace scaffold is only for standalone validation.
The declarations target the lexical ClassMethods modules. No evidence
of live inclusion, application slots, product behavior or rename safety.

LoopLookup.selected uses NormalUnion.Result for the loop. Resolution
can supply arbitrary constants. On normal acceptance the Class case
requires a class and a truthy comparison. The helper case accepts
modules excluding classes. On ordinary exhaustion the value is nil.
A raising nil guard removes that alternative. Assume normal ===,
truth tests, local block completion, stable dispatch, ordinary nil?
on selected objects, a nonreturning raise and cleanup that preserves
pending normal payloads or raises. Input coverage, source extraction,
the tag map and faithful RBS interpretation remain obligations. Reject
on source digest drift or unsupported guards.

On MRI an arbitrary true block returns a String constant and a block
break escapes with a Symbol. Do not specialize the common method for
unknown callers. The script tests the actual lookup method and synthetic
blocks. It does not boot an application.

## Cleanup and isolated callers

LoopCleanup.checked proves that a finite stream of candidate steps
simulates the loop and the emitted type bounds every normal result.
A raising condition or raising cleanup has no normal value. An ordinary
cleanup preserves the pending break and a failed guard consumes one
candidate. The stream abstracts the successive shorter names. A nonlocal
override in cleanup is outside the model.

The separate loop_runtime.rb probes five real wrapper methods with
synthetic constants. Each has the expected module owner, arity and
lookup implementation. Direct and second-candidate hits give ten
expected results. Three misses per site give nine specific exceptions
and six nil results. This checks dispatch in one process only. It
does not establish source-to-model equivalence or all live dispatches.

## Repeated reads and same-name dispatch

A synthetic ActionView test subclass inherits exactly the same helper
wrapper and replaces only the nested lookup. Testing Enumerable and
returning a Symbol breaks Module?. Returning Comparable, String (itself a
Class object, hence a Module) or nil instead still fits. These are synthetic
controls inspired by a peer's repeated-read observation. No external test
framework was loaded. Check the nested dispatch separately even if the
outer method's owner matches. A subclass can change that dispatch. The
lexical RBS is conditional and must not be installed globally.

LookupDispatch.twice gives a sufficient predicate-preservation rule.
exactDouble proves the exact criterion for normal calls. If the guard
passes, the second result must satisfy the emitted type. Equality of object
identity is stronger than necessary. No inferred stability follows from
the name of the reader or the guard on its first result.

## Receiver-specific withdrawal replay

    bash verification/derive/peer6/m7/loop_release.sh tmp/r91/lookupRelease1

claims.json SHA256 892e89c17c49dacfd17405a9f11d76c1b35b834f6200a062294f98c61212a393.

Check original names, both lexical owners, receiver name, source digests
and source lines for both calls. LoopRelease.result connects equality
of evidence and a normal model run to membership in the return fragment.
The harness requires an intact five-site baseline before simulating cuts.
Each of five nested owner substitutions removes its own declaration.
The unchanged file retains five and dropping all observations leaves zero.
All seven decoded files match the independently edited original byte for
byte and validate with the namespace scaffold. Forty additional individual
field mutations are rejected. This is conditional on evidence integrity,
method identity and unchanged facts. The RBS text alone does not encode
the receiver restriction. Do not distribute it as a module-wide contract.
