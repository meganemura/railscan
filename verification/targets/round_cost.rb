# frozen_string_literal: true

# Measuring scaffold, not for main: runs facts, rbs, and check on a copy
# of the app with types_from_bodies off, then on, timing each command and
# each phase inside it (round_timer.rb, loaded with -r).
#   ruby verification/targets/round_cost.rb <app> <output folder>
require "fileutils"
require "json"
require "open3"

app, out = ARGV
FileUtils.mkdir_p(out)
copy = "#{out}/app"
system("cp", "-a", app, copy, exception: true)
timer = File.expand_path("round_timer.rb", __dir__)
rows = []
run = lambda do |label, *cmd|
  env = { "SIGFACTORY_CHECKER" => "scarp", "BUNDLE_GEMFILE" => nil, "T336_OUT" => "#{out}/phases.jsonl" }
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  _, err, status = Open3.capture3(env, "/usr/bin/time", "-f", "MAXRSS %M", "bundle", "exec", "ruby", "-rbundler/setup", "-r", timer, "-e", %(load Gem.bin_path("sigfactory", "sigfactory")), "--", *cmd, chdir: copy)
  seconds = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(2)
  rss = err[/MAXRSS (\d+)/, 1].to_i
  rows << { "label" => label, "command" => cmd.first, "exit" => status.exitstatus, "seconds" => seconds, "max_rss_kb" => rss }
  warn "#{label} #{cmd.first}: #{seconds}s, #{rss} KB, exit #{status.exitstatus}"
  warn err.lines.last(5).join unless status.exitstatus.zero? || cmd.first == "check"
end
config = File.join(copy, "config/sigfactory.rb")
File.open(config, "a") { _1.puts "", "Sigfactory.check_templates = true" }
run.("off", "facts"); run.("off", "rbs"); run.("off", "check", "--json", "--no-baseline", "--frozen")
File.open(config, "a") { _1.puts "Sigfactory.types_from_bodies = true" }
run.("on", "facts"); run.("on", "rbs"); run.("on", "check", "--json", "--no-baseline", "--frozen")
run.("on-kept", "rbs")
File.write("#{out}/round_cost.json", JSON.pretty_generate(rows) + "\n")
FileUtils.rm_rf(copy)
