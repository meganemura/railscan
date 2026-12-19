require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   def add(x)
     scopes.tap { |a| a << x }
   end
   def last = scopes.last
   private
   def scopes
     @scopes ||= [nil]
   end
 end
 SRC
 eval(src)
 x=Hidden.new; x.add(42);p x.last
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 puts text
 raise unless x.last==42 && text.match?(/def last: .* -> untyped$/)
end
