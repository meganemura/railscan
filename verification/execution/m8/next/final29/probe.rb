require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   def result(x)
     self == x
   end
 end
 Hidden.class_eval do
   define_method(:==) { |x| "changed" }
 end
 SRC
 eval(src)
 p Hidden.new.result(1)
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 puts text
 raise unless Hidden.new.result(1)=="changed" && text.match?(/def result: .* -> untyped$/)
end
