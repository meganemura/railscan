#!/usr/bin/env bash
set -euo pipefail
f=$(realpath "$(dirname "$0")")
if [[ $1 == - ]]; then input=-; else input=$(realpath "$1"); fi
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
cd "$d"
# Both standalone tools define main. Compile their library prefixes only.
export LEAN_PATH=$d
mods=(Composition StringBody)
entry=Joint
if [[ ${2:-} == bundle ]]; then mods+=(Joint Primary); entry=Bundle; fi
if [[ ${2:-} == live ]]; then mods+=(Joint Primary Bundle); entry=Live; fi
if [[ ${2:-} == requests ]]; then mods=(Params Lookup); entry=Requests; fi
if [[ ${2:-} == outcomes ]]; then mods=(Params Lookup Requests); entry=Outcomes; fi
if [[ ${2:-} == pick ]]; then mods=(Params Lookup Requests Outcomes); entry=Pick; fi
if [[ ${2:-} == keys ]]; then mods=(Params Lookup Requests Outcomes Pick); entry=Keys; fi
if [[ ${2:-} == pairs ]]; then mods=(Params Lookup Requests Outcomes Pick Keys); entry=Pairs; fi
if [[ ${2:-} == actions ]]; then mods=(Params Lookup Requests Outcomes Pick Keys Pairs); entry=Actions; fi
if [[ ${2:-} == graphs ]]; then mods=(Params Lookup Requests Outcomes Pick Keys Pairs Actions); entry=Graphs; fi
if [[ ${2:-} == pages ]]; then mods=(Params Lookup Requests Outcomes Pick Keys Pairs Actions Graphs); entry=Pages; fi
if [[ ${2:-} == nav ]]; then mods=(Params Lookup Requests Outcomes Pick Keys Pairs Actions Graphs Pages); entry=Navigation; fi
if [[ ${2:-} == predicates ]]; then mods=(Params Lookup Requests Outcomes Pick Keys Pairs Actions Graphs Pages Navigation); entry=Predicates; fi
if [[ ${2:-} == ruby ]]; then lean -o SourceExits.olean "$f/../proof_ir/SourceExits.lean" --root="$f/../proof_ir"; mods=(); entry=RubyEval; fi
if [[ ${2:-} == control ]]; then lean -o SourceExits.olean "$f/../proof_ir/SourceExits.lean" --root="$f/../proof_ir"; mods=(RubyEval); entry=Control; fi
if [[ ${2:-} == effects ]]; then lean -o SourceExits.olean "$f/../proof_ir/SourceExits.lean" --root="$f/../proof_ir"; mods=(RubyEval Control); entry=EffectProbe; fi
for mod in "${mods[@]}"; do
  sed '/^def main /,$d' "$f/$mod.lean" >"$mod.lean"
  lean -o "$mod.olean" "$mod.lean"
done
lean --run "$f/$entry.lean" "$input" "${@:3}"
