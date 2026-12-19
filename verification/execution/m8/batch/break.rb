require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   def bare = [1].each { break }
   def rev = [1].reverse_each { break }
   def carried = [1].each { break "s" }
   def normal = [1].each { next }
   def nested = [1].each { [2].each { break } }
   def looped = [1].each { while true; break; end }
   def send_it; x=[1].each { break }; accept(x); end
   private def accept(v) = v
   def copied; x=[1].each { break }; x; end
   def init; @a=[1].each { break }; end
   def read = @a
 end
 SRC
 eval(src)
 obj=Hidden.new
 p [:bare,:rev,:carried,:normal,:copied,:init,:read].map{|k|obj.send(k)}
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
puts text
 raise unless [:bare,:rev,:copied,:init,:read,:send_it].all? { |k| obj.send(k).nil? } && obj.carried=="s"
 raise unless obj.nested==[1]
 raise unless text.match?(/def nested:.* -> untyped$/) unless File.basename(Dir.pwd)=="main"
 [:looped,:normal].each { |k| raise unless obj.send(k)==[1] && text.match?(/def #{k}:.* -> ::Array/) }
 expected=File.basename(Dir.pwd)=="main" ? "::Array[::Integer]" : "untyped"
 [:bare,:rev,:carried,:copied,:init,:accept,:send_it].each { |k| raise k.to_s unless text.lines.grep(/def #{k}:/).fetch(0).strip.end_with?("-> #{expected}") }
 raise unless text.include?("accept: (#{expected} v)")
end
