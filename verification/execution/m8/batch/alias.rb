require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 a="class Hidden\n def number = 1\n alias item number\nend"
 b="class Hidden\n def label = 's'\n alias item label\nend"
 File.write("#{root}/lib/a.rb",a)
 File.write("#{root}/lib/b.rb",b)
 load "#{root}/lib/b.rb"
 load "#{root}/lib/a.rb"
 raise unless Hidden.new.item==1
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 puts text
 expected=ENV["SIGFACTORY_OVERRIDES_ALIASES"]=="1" && File.basename(Dir.pwd)=="on" ? "::String" : "untyped"
 raise unless text.lines.grep(/def item:/).first.strip.end_with?("-> #{expected}")
end
