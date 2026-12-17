# frozen_string_literal: true

require "sigfactory/scarp_project"
require "scarp"
require "json"
require "digest"
require "tmpdir"
require "fileutils"

checker,app,sig,out,overlay = ARGV
klass = {"scarp"=>Sigfactory::ScarpProject,"steep"=>Sigfactory::Project}.fetch(checker)
raise if File.exist?(out)
Dir.mktmpdir do |root|
  paths = Dir["app/**/*.rb",base:app].sort
  raise if paths.empty?
  sources = paths.to_h do |path|
    FileUtils.mkdir_p(File.dirname("#{root}/#{path}"))
    FileUtils.cp("#{app}/#{path}","#{root}/#{path}")
    [path,Digest::SHA256.file("#{root}/#{path}").hexdigest]
  end
  libs = JSON.parse(File.read(File.expand_path("../../libs.json",sig)))
  config = File.read("#{__dir__}/Steepfile").sub('  signature "sig"') do
    libs.map { |lib| "  library #{lib.dump}" }.join("\n") + "\n  signature \"sig\""
  end
  File.write("#{root}/Steepfile",config)
  FileUtils.mkdir_p("#{root}/sig/sigfactory")
  [sig,overlay].compact.each do |dir|
    raise unless File.directory?(dir)
    FileUtils.cp_r("#{dir}/.","#{root}/sig/sigfactory")
  end
  project = klass.new(root)
  files = project.call_files(paths)
  errors = files.reject { _1["calls"] }
  warn [files.first["diagnostics"]&.first,files.map { _1["status"] }.tally].inspect if errors.any?
  raise [project.failed,errors.map { _1["path"] }].inspect unless project.failed.empty? && errors.empty?
  diagnostics = files.flat_map do |f|
    f.fetch("diagnostics").map { |d| [f["path"],d["start"],d["code"],d["message"]] }
  end
  calls = files.flat_map do |f|
    f.fetch("calls").map { |c| [f["path"],*c.values_at("start","end","method_name","method_decls","return_type")] }
  end
  File.open(out,"wx") { _1.write(JSON.generate({checker:,libs:,sources:,diagnostics:,calls:})) }
  p [checker,paths.size,diagnostics.size,calls.size]
end
