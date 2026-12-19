#!/usr/bin/env bash
set -euo pipefail
o=$1
mkdir "$o"
for file in bodies.rb tree_digest.rb tree_digest_form.json;do
  git show "f8a0890dc6afe54c00f763dbcd192146f77382a7:lib/sigfactory/$file" > "$o/$file"
done
for location in activerecord/lib/active_record/{suppressor,transactions,validations,persistence,callbacks}.rb activemodel/lib/active_model/attribute_assignment.rb;do
  mkdir -p "$o/${location%/*}"
  curl -fsSL "https://raw.githubusercontent.com/rails/rails/439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/$location" -o "$o/$location"
done
(cd "$o" && sha256sum *.rb *.json */lib/*/*.rb)
