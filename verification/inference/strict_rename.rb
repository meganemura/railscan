# frozen_string_literal: true

require "open3"
require "json"
require "scarp"
require "bundler"

def rename(root, write, target = "Token#stamp")
  tydy = File.expand_path(ENV.fetch("TYDY"))
  command = ["bundle", "exec", "ruby", "-I#{tydy}/lib", "#{tydy}/exe/tydy", "rename",
             target, "mark", "--root", root, "--strict", "--checker", Scarp.executable]
  command << "--write" if write
  env = Scarp.command_env.merge("BUNDLE_GEMFILE" => "#{tydy}/Gemfile")
  out, err, status = Bundler.with_unbundled_env do
    Open3.capture3(env, *command)
  end
  rows = out.lines.map { JSON.parse(_1) }
  warn rows.filter_map { _1["blocker"] }.inspect if ENV["SHOW_BLOCKERS"]
  result = rows.last&.fetch("result", nil)
  raise [err, out].inspect unless result && [0, 1].include?(status.exitstatus)
  [result, rows.filter_map { _1["edit"] }]
end
