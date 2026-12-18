# frozen_string_literal: true
# Run ③ locations133.rb just after the original runner, in the same boot.
require "sigfactory"
dir,script,root = ARGV.map { File.expand_path(_1) }
Dir.mkdir(dir)
shim = "#{dir}/observe.rb"
File.open(shim,"wx") do |file|
  file.puts "load #{Sigfactory::Workspace::RUNNER.dump}"
  file.puts "dir = #{dir.dump}", "script = #{File.realpath(script).dump}"
  file.write <<~'RUNNER'
    require "digest"
    raw = File.expand_path(ARGV.fetch(0))
    token = "#{dir}/#{Process.pid}-#{Digest::SHA256.file(raw).hexdigest}"
    ENV["BRIDGE_FACTS"] = raw
    ENV["BRIDGE_LOCATIONS"] = "#{token}.locations"
    load script
    File.open("#{token}.raw","wbx") { _1.write(File.binread(raw)) }
  RUNNER
end
Sigfactory::Workspace.send(:remove_const,:RUNNER)
Sigfactory::Workspace.const_set(:RUNNER,shim)
Dir.chdir(root) do
  exit Sigfactory::CLI.new.run(["rbs"])
end
