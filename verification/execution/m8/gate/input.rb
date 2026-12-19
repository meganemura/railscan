require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   def foo; x=while true; break "s"; end; accept(x); end
   private def accept(v) = v
 end
 SRC
 eval(src)
 obj=Hidden.new
 raise unless obj.foo=="s"
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 expected=File.basename(Dir.pwd)=="combined" ? "nil" : "untyped"
 raise unless text.include?("accept: (#{expected} v)")
 puts text
end
