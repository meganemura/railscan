require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   def argument; x=while true; break "s"; end; [].fetch(0,x); end
   def safe; x=while true; break "s"; end; x&.itself; end
   def passed; x=while true; break "s"; end; [x].first; end
   def direct; while true; break "s"; end; end
   def copied; x=while true; break "s"; end; x; end
   def wrapped; x=while true; break "s"; end; x.itself; end
   def init; x=while true; break "s"; end; @a=x.itself; end
   def read = @a
   def done; while true; break "s"; end; 1; end
 end
 SRC
 eval(src)
 obj=Hidden.new
 p [:argument,:safe,:passed,:direct,:copied,:wrapped,:init,:read,:done].map{|k| obj.send(k)}
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 raise unless [:argument,:safe,:passed,:direct,:copied,:wrapped,:init,:read].all? { |k| obj.send(k)=="s" } && obj.done==1
 dir=File.basename(Dir.pwd)
 [:argument,:safe,:passed,:direct,:copied,:wrapped,:init,:read,:done].each do |k|
   expected=k==:done ? "::Integer" : (%w[trial forward call combined].include?(dir) || (dir=="loops" && [:direct,:copied].include?(k)) ? "untyped" : "nil")
   raise k.to_s unless text.lines.grep(/def #{k}:/).fetch(0).strip.end_with?("-> #{expected}")
 end
 puts text
end
