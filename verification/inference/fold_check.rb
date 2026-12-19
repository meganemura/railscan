# frozen_string_literal: true
require "sigfactory"
require "tmpdir"
require "json"
require "fileutils"
root,sig,extra = ARGV.map { File.expand_path(_1) }
libs = Sigfactory::Facts.load("#{root}/.sigfactory/facts.json").libraries.loaded
source = File.read("#{__dir__}/fold_storage_test.rb").split("src = <<~SOURCE\n").fetch(1).split("\nSOURCE").first.gsub(/^  /,"")
source = File.read(ARGV[3]) if ARGV[3]
Dir.mktmpdir do |copy|
  %w[app test Steepfile].each { FileUtils.cp_r("#{root}/#{_1}",copy) }
  File.write("#{copy}/app/detail_index.rb",source)
  Dir.mkdir("#{copy}/sig")
  FileUtils.cp_r(sig,"#{copy}/sig/sigfactory")
  FileUtils.cp(extra,"#{copy}/sig/fold.rbs")
  project = Sigfactory::Project.open(copy)
  project.reading(libs)
  notes = project.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
  paths = project.checked_files
  raise unless paths.include?("app/detail_index.rb")
  calls = project.call_files(paths).flat_map do |file|
    raise unless file["status"] == "typed"
    file["calls"].map { [[file["path"],*_1.values_at("start","end","method_name")],*_1.values_at("kind","method_decls","return_type")] }
  end
  raise unless project.failed.empty?
  puts JSON.generate(notes:,calls:,paths:paths.sort)
end
