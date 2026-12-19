# Indirect loop values

    bash verification/derive/peer6/m7/loop_copies.sh tmp/r91/copies1

Use a fresh binding or object identity and a name as a cell. A completed
loop of unknown type can supply any value. Assignment copies that value,
not a dependency on future rebindings. The transfer forgets shadowed
or overwritten values only at the exact destination. In nine synthetic
examples five outputs remain unknown and four regain Integer. All nine
retain the unrelated Integer. The ||= transfer conservatively merges
even when the left operand is provably truthy.

LoopCopies.joined proves integer membership for a present final cell
with a nonempty integer-only bound. The check covers finite sequences,
including value copies, joins and ordinary short circuit assignment
between already evaluated cells. Requires correct cell resolution,
modeled branch and operand effects, explicit initialization (including
nil), and a normal evaluation. No Ruby extractor or live app claims.
