# frozen_string_literal: true
require "test_helper"
require_relative "replacement_slice"
Dir.mktmpdir do |root|
  src = <<~CODE
    class Replace
      def alias_write
        x = [1].each { break }
        t = 2
        x = t
        x
      end
      def indirect
        x = [1].each { break }
        t = [1,2]
        y = t
        x = y
        x
      end
      def later
        x = [1].each { break }
        t = :s
        x = t
        t = 9
        x
      end
    end
  CODE
  Probe.write(root,"replace.gemspec",'Gem::Specification.new { |s| s.name = "replace" }')
  Probe.write(root,"lib/replace.rb",src)
  %w[init rbs].each do |cmd|
    File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n") if cmd == "rbs"
    status,_,err = Shop.sigfactory(root,cmd)
    raise err unless status.zero?
  end
  file = File.join(root,"sig/sigfactory/replace.rbs")
  text = File.read(file)
  2.times do |i|
    if i == 1
      Prism.parse(src).value.statements.body.first.body.body.each do |fn|
        type = ReplacementSlice.derive(fn).fetch(:type)
        text.sub!(/(def #{fn.name}: .* -> )untyped$/, "\\1#{type}")
      end
      File.write(file,text)
    end
    raise unless text.lines.grep(/def /).count { _1.end_with?(" -> untyped\n") } == (i.zero? ? 3 : 0)
    p text.lines.grep(/def /)
    project = Shop.project(root)
    raise unless project.diagnostics.empty? && project.failed.empty?
  end
  require File.join(root,"lib/replace.rb")
  r = Replace.new
  raise unless [r.alias_write,r.indirect,r.later] == [2,[1,2],:s]
end
