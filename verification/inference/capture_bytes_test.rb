# frozen_string_literal: true
require "tmpdir"
require "digest"
# Exercise the exact embedded runner after the CLI has written its raw facts.
body = File.read(File.join(__dir__,"capture_locations.rb")).split("<<~'RUNNER'\n").fetch(1).split("\n  RUNNER").first
Dir.mktmpdir do |dir|
  script = File.join(dir,"noop.rb")
  File.write(script,"")
  raw = File.join(dir,"facts")
  File.binwrite(raw,"投票".b + "\xFF".b)
  ARGV.replace([raw])
  eval(body,binding)
  copy = Dir["#{dir}/*.raw"].fetch(0)
  raise unless File.binread(copy) == File.binread(raw)
  begin
    eval(body,binding)
    raise "overwrote capture"
  rescue Errno::EEXIST
  end
end
