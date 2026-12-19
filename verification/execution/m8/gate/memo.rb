require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   def size = @size ||= 3
   def weight = @weight ||= 3
   def set; @weight="x"; end
 end
 SRC
 eval(src)
 obj=Hidden.new
 obj.set; raise unless obj.size==3 && obj.weight=="x"
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 raise unless text.match?(/def size:.* -> ::Integer$/) && text.match?(/def weight:.* -> untyped$/)
 puts text
end
