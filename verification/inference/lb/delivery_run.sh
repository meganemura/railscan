#!/usr/bin/env bash
# frozen app with facts and generated signatures, checker, mode, fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
export SIGFACTORY_CHECKER=$2
if [[ -x /usr/bin/time ]] && /usr/bin/time -f '' true 2>/dev/null; then
  exec /usr/bin/time -f 'elapsed_s %e maxrss_kib %M' -a -o /dev/stdout bundle exec ruby -Ilib "$dir/delivery_state.rb" "$1" "$4" "$3"
fi
ruby - "$dir/delivery_state.rb" "$1" "$4" "$3" <<'RB'
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
system("bundle", "exec", "ruby", "-Ilib", *ARGV, exception: true)
puts "elapsed_s #{Process.clock_gettime(Process::CLOCK_MONOTONIC) - start} maxrss_kib 欠測"
RB
