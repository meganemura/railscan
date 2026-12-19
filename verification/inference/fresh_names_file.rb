# frozen_string_literal: true
require "test_helper"
require_relative "fresh_names"
require "digest"
Sigfactory::PlainShadows.prepend(FreshNames) if ENV["FRESH"] == "1"
ARGV.each do |path|
  Dir.mktmpdir do |root|
    FileUtils.mkdir_p(File.join(root,"lib"))
    File.write(File.join(root,"probe.gemspec"),"Gem::Specification.new { |s| s.name = 'probe' }")
    FileUtils.cp(path,File.join(root,"lib"))
    status,_,err = Shop.sigfactory(root,"init")
    raise err unless status.zero?
    File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
    status,_,err = Shop.sigfactory(root,"rbs")
    raise err unless status.zero?
    rows = JSON.parse(File.read(File.join(root,".sigfactory/results.json"))).fetch("methods")
    puts JSON.generate(file:path,digest:Digest::SHA256.file(path).hexdigest,rows:)
  end
end
ARGV.clear
