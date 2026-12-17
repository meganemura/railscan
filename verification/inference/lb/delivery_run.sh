#!/usr/bin/env bash
# frozen app with facts and generated signatures, checker, mode, fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
export SIGFACTORY_CHECKER=$2
python3 - "$dir/delivery_state.rb" "$1" "$4" "$3" <<'PY'
import resource,subprocess,sys,time
start=time.monotonic()
subprocess.run(["bundle","exec","ruby","-Ilib",*sys.argv[1:]],check=True)
print("elapsed_s",time.monotonic()-start,"maxrss_kib",resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss)
PY
