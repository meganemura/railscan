require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   define_method("fail") { nil }
   def initialize(ok)
     if ok
       @label=1
     else
       fail
     end
   end
   def read = @label
 end
 SRC
 eval(src)
 p Hidden.new(false).read
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 raise unless Hidden.new(false).read.nil? && text.lines.grep(/def read:/).fetch(0).include?("nil")==(File.basename(Dir.pwd)=="candidate")
 puts text
end
