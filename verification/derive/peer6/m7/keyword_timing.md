# Conversion order across forwarding

    d=verification/derive/peer6/m7
    lean "$d/KeywordTiming.lean"
    ruby "$d/keyword_control.rb"

On Ruby 3.4.8 the explicit keyword binding and the forwarding wrapper
agree on three successes, three argument errors and three type errors
for fixed conversion results. The first hypothesis that type errors
always precede entry failed on all three forwarding cases. The entry
write survived. A to_hash observing that write returns an empty map in
the explicit case and one key after deferred entry. Only the explicit
case returns normally. This refutes a rewrite based on shape alone.

The model separates entry from conversion. For a zero-argument target,
stable conversion class and cardinality suffice for outcome equality.
Commuting state effects and a redundant entry effect on invalid conversion
also suffice for equality of final states. Model exclusions include
arbitrary exceptions, reentrancy, nonlocal jumps, message text and target
effects. The Ruby observations are isolated controls. Do not assume this
order for other call syntax or versions without an independent bridge.
