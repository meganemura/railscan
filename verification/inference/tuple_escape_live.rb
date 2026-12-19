# frozen_string_literal: true
require "test_helper"
require_relative "tuple_escape_test"
Dir.mktmpdir do |root|
  Probe.write(root,"probe.gemspec",'Gem::Specification.new { |s| s.name = "probe" }')
  Probe.write(root,"lib/probe.rb",RowExample::SOURCE)
  %w[init rbs].each do |cmd|
    File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n") if cmd == "rbs"
    status,_,err = Shop.sigfactory(root,cmd)
    raise err unless status.zero?
  end
  file = File.join(root,"sig/sigfactory/row_table.rbs")
  base = File.read(file)
  fact = RowExample.infer(RowExample::SOURCE)
  signature = fact[:signature]
  [nil,signature,signature.sub("[::Integer, ::Symbol, ::String]","::Array[::Integer | ::Symbol | ::String]")].each do |type|
    text = type ? base.sub(/(def scan: .* -> )untyped$/,"\\1#{type}") : base
    File.write(file,text)
    project = Shop.project(root)
    errors = project.diagnostics(["lib/probe.rb"]).map { |d,_| [d.line,d.message] }
    raise unless project.failed.empty?
    puts JSON.generate(checker:project.class.name,method:text.lines.grep(/def scan/),errors:)
  end
  require File.join(root,"lib/probe.rb")
  values = [:skip,:empty,1,2,3].map { RowTable.new.scan(_1) }
  raise unless values == [true,nil,nil,nil,[[1,:blue,"blue"],[2,:red,"red"]]]
end
