# frozen_string_literal: true
require "sigfactory"
require "tmpdir"
require "fileutils"
require "json"
root,*dirs = ARGV
facts = Sigfactory::Facts.load("#{root}/.sigfactory/facts.json")
dirs.each do |dir|
  Dir.mktmpdir do |copy|
    %w[Steepfile app].each { FileUtils.cp_r("#{root}/#{_1}",copy) }
    Dir.mkdir("#{copy}/sig")
    FileUtils.cp_r(dir,"#{copy}/sig/sigfactory")
    p = Sigfactory::Project.new(copy)
    p.reading(facts.libraries.loaded)
    entries = p.diagnostics.map { |d,_| d.to_s.gsub(copy,".") }.sort
    raise p.failed.inspect unless p.failed.empty?
    puts JSON.generate(entries)
  end
end
