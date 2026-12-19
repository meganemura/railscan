# frozen_string_literal: true
require "test_helper"
require_relative "alias_definition_hold"
Sigfactory::PlainShadows.prepend(AliasDefinitionHold) if ENV["HOLD_DEF"] == "1"
src = <<~'SRC'
  class Events
    def bounds = "kept"
    def on_bounds = "old"
    def replacement = 42
    %i[bounds].each { |id| alias_method "on_#{id}", :replacement }
    def independent = bounds
    def exposed = on_bounds
  end
SRC
scope = Module.new
scope.module_eval(src)
item = scope.const_get(:Events).new
raise unless item.independent == "kept" && item.exposed == 42
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p(File.join(dir,"lib"))
  File.write(File.join(dir,"probe.gemspec"),"Gem::Specification.new { |s| s.name = 'probe' }")
  File.write(File.join(dir,"lib/probe.rb"),src)
  status,_,err = Shop.sigfactory(dir,"init")
  raise err unless status.zero?
  File.write(File.join(dir,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(dir,"rbs")
  raise err unless status.zero?
  rows = JSON.parse(File.read(File.join(dir,".sigfactory/results.json"))).fetch("methods")
  result = rows.to_h { |r| [r["name"],r["type"]] }
  p result
  raise unless result.fetch("exposed").nil?
  raise unless result.fetch("independent") == (ENV["BASE"] ? nil : "::String")
  raise unless result.fetch("on_bounds") == (ENV["HOLD_DEF"] ? nil : "::String")
end
