#!/usr/bin/env bash
set -eu
unset DATABASE_URL
export RAILS_ENV=development
dir="$(cd "$(dirname "$0")" && pwd)"
mkdir "$1"
run="$(cd "$1" && pwd)"
ruby "$dir/job_fixture.rb" "$run/source" "$PWD/test/fixture/shop"
cat > "$run/source/app/jobs/pair_job.rb" <<'RUBY'
class PairJob < ActiveJob::Base
  def perform(customer, cursor)
    "done"
  end
end
RUBY
cat > "$run/source/app/jobs/ping_job.rb" <<'RUBY'
class PingJob < ActiveJob::Base
  def perform
    12
  end
end
RUBY
cat > "$run/source/app/services/inject.rb" <<'RUBY'
class Inject
  def ask(cursor)
    PairJob.perform_later(Customer.first!, cursor)
    PingJob.perform_later
  end
end
RUBY
(cd "$run/source" && ruby bin/rails db:schema:load)
for checker in scarp steep; do
  export SIGFACTORY_CHECKER=$checker
  cp -r "$run/source" "$run/$checker"
  bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$run/$checker"
  bundle exec ruby -Ilib "$dir/job_inventory.rb" "$run/$checker" "$run/$checker.json"
done
