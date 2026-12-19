require "json"
require "tmpdir"
require "fileutils"
require "rbconfig"
root = ARGV.fetch(0)
Dir.mktmpdir do |tmp|
  FileUtils.mkdir_p("#{tmp}/sig/sigfactory")
  hosts = JSON.parse(File.read("#{root}/concern_hosts.json"))
  FileUtils.cp("#{root}/concern_hosts.json", tmp)
  hosts.each do |h|
    path = h.fetch("site").first
    FileUtils.mkdir_p(File.dirname("#{tmp}/#{path}"))
    FileUtils.cp("#{root}/#{path}", "#{tmp}/#{path}")
  end
  run = lambda do |name, held|
    system({"HOLD"=>held}, RbConfig.ruby, "#{__dir__}/#{name}.rb", tmp, exception: true)
  end
  count = -> { JSON.parse(File.read("#{tmp}/nonnull_filters.json")).size }
  run.call("host_states", "::Username")
  run.call("nonnull_filters", "")
  raise unless count.call.zero?
  rows = JSON.parse(File.read("#{tmp}/host_states.json"))["changes"]
  raise unless rows.select { |r| r["active"] }.map { |r| r["key"] }.sort == %w[email token]
  run.call("host_states", "")
  run.call("nonnull_filters", "stable_reader")
  raise unless count.call.zero?
  run.call("nonnull_filters", "")
  raise unless count.call == 1
  file = "#{tmp}/" + JSON.parse(File.read("#{tmp}/nonnull_filters.json")).first["file"]
  original = File.read(file)
  [original.sub("[A-Za-z0-9]", ""), original.sub("username_regex =", "mutate!; username_regex =")].each do |src|
    raise if src == original
    File.write(file, src)
    run.call("nonnull_filters", "")
    raise unless count.call.zero?
  end
end
# Repeated evaluation is independently necessary even for a nonempty pattern.
values = ["abc", nil]
raise unless /\A[a-z]+\z/.match?(values.shift.to_s) && values.shift.nil?
