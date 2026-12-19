# Precondition: tmp/allbool frozen checker input. Use an isolated copy.
set -eu
test -z "${HOLD:-}" || exit 2
d=$PWD/verification/dispatch/actions
root=tmp/${1:?new directory}
mkdir "$root"
cp -r tmp/allbool/{app,sig,Steepfile} "$root/"
export SCARP_RBS_DIR=$(bundle show rbs)
check_jobs() {
  (cd "$root" && ../sc1755/target/debug/scarp check --format=json --calls --results --output="$PWD/$1.json") || test $? = 1
  ruby "$d/lb_check_tail.rb" tmp/allbool/base.json "$root/$1.json"
}
bundle exec ruby "$d/lb_job_paths.rb" tmp/allbool "$root/p1"
cp "$root"/p1/*.rbs "$root/sig/sigfactory/"
check_jobs r1
for i in 2 3 4 5 6;do
  prev=$((i-1))
  bundle exec ruby "$d/lb_job_forward.rb" "$root/p$prev" "$root/r$prev.json" "$root/p$i"
  if diff -qr "$root/p$prev" "$root/p$i";then
    echo "stable after $prev"
    break
  fi
  cp "$root"/p"$i"/*.rbs "$root/sig/sigfactory/"
  check_jobs "r$i"
done
# Separate hypothesis on generated predicates. No new application def counted.
sed -i '/^class ::User </a\  def email_messages?: () -> bool\n  def pushover_messages?: () -> bool' "$root/sig/sigfactory/user.rbs"
check_jobs store
