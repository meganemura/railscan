# frozen_string_literal: true
require "test_helper"
require_relative "replacement_join"
Dir.mktmpdir do |root|
  src = <<~CODE
    class Replace
      def choose(flag)
        x = [1].each { break }
        if flag
          x = 2
        else
          x = :sym
        end
        x
      end
      def early(flag)
        x = [1].each { break }
        if flag
          return
        else
          x = 3
        end
        x
      end
      def indirect(flag)
        x = [1].each { break }
        if flag
          t = 2
        else
          t = 3
        end
        x = t
        x
      end
      def partial(flag)
        x = [1].each { break }
        x = 3 if flag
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
  3.times do |i|
    if i > 0
      Prism.parse(src).value.statements.body.first.body.body.each do |fn|
        plan = ReplacementJoin.derive(fn,standard_iteration:i == 2) or next
        type = plan.fetch(:type)
        text.sub!(/(def #{fn.name}: .* -> )untyped$/, "\\1#{type}")
      end
      File.write(file,text)
    end
    raise unless text.lines.grep(/def /).count { _1.end_with?(" -> untyped\n") } == [4,1,0].fetch(i)
    p text.lines.grep(/def /)
    project = Shop.project(root)
    errors = project.diagnostics.map { |d,_| [d.line,d.message] }
    p errors
    raise unless project.failed.empty? && (i == 2 || errors.empty?)
  end
  require File.join(root,"lib/replace.rb")
  r = Replace.new
  raise unless [true,false].map { |f| [r.choose(f),r.early(f),r.indirect(f),r.partial(f)] } == [[2,nil,2,3],[:sym,3,3,nil]]
end
