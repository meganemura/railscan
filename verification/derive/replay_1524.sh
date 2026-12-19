#!/usr/bin/env bash
set -euo pipefail
f=$(realpath "$(dirname "$0")")
root=$(realpath "$1")
mkdir "$2"
d=$(realpath "$2")
ruby "$f/request_bundle.rb" "$root" "$d/requests"
ruby "$f/outcomes.rb" "$root" "$d/requests" "$d/exits"
ruby "$f/pick.rb" "$root" "$d/exits" "$d/pick"
ruby "$f/keys.rb" "$root" "$d/pick" "$d/keys"
ruby "$f/pairs.rb" "$root" "$d/keys" "$d/pairs"
ruby "$f/story_actions.rb" "$root" "$d/pairs" "$d/keys" "$d/actions"
ruby "$f/graphs.rb" "$root" "$d" "$d/graphs"
ruby "$f/pages.rb" "$root" "$d" "$d/pages"
ruby "$f/namespace_audit.rb" "$root" "$d/pages/arm0.rbs" "$d/audit"
ruby "$f/navigation.rb" "$root" "$d" "$d/nav"
ruby "$f/namespace_audit.rb" "$root" "$d/nav/arm0.rbs" "$d/nav_audit"
ruby "$f/predicates.rb" "$root" "$d" "$d/predicates"
ruby "$f/namespace_audit.rb" "$root" "$d/predicates/arm0.rbs" "$d/predicate_audit"
ruby "$f/control.rb" "$root" "$d" "$d/control"
ruby "$f/namespace_audit.rb" "$root" "$d/control/candidate.rbs" "$d/control_audit"
cd "$d/actions"
sha256sum -c <<'CHECK'
2694148b1188e058a71f66be0db1f05f0000a0ec6b6759ad198b7b9b01cba199  ../control/candidate.rbs
02cde46bc15f45e95d1ba5f017c7fa7816a381118be3ffc3817cb955cc80249e  ../control_audit/assembled.rbs
cd11e2181d66a15427d4a9eff73ba74e1c2a4a9793d42cb55f34b0731103459e  ../predicates/arm0.rbs
96d5b4f76619e0bdeeefaa2e00534981f0c6a5354974a36b55b6738f5df11e82  ../predicate_audit/assembled.rbs
6020fc78f9892abc196c391d5da2f583f5c2b93027eb69060da279be6edcd00c  ../nav/arm0.rbs
a8a6e624682e626e84a93e662808b18cb1481bd57b0b30994da08c857d39691a  ../nav_audit/assembled.rbs
0fecde606d28fde9a61512e615cc2622f06117e3688b3ac79abf75a6026c657f  ../audit/assembled.rbs
009d42a3951a162f724a218a29fc845f7526e62c4ba3faa086abb61eb6711a7a  ../pages/arm0.rbs
d5588050c2af9b4eda185b5bb367d7cca4d83cec4e4e2243413dc3a2733eaa86  ../graphs/arm0.rbs
9b2970ae137303dc94a9b31a28a8fba19fbb95ac83a8923810d77709268f6967  ../graphs/arm7.rbs
3d439022ff28d6046f89ef4bc7bf72adcda11df2cbc4d4fd2e2aa2ca477abce9  ../graphs/arm8.rbs
a66d035f3a49c1c55ff5ddd8d83febe19f6d3ad3cfc3d230cbe0777fa54b5f89  arm0.rbs
c43cc5c3312221d910bf6a7bc39d7ec1c79807d27eb751fb2e7835f5778a1a5c  no_schema.rbs
CHECK
