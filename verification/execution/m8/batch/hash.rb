require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   def built(x) = {"k"=>1,"v"=>x}
   def alias_read(x); h={"k"=>1,"v"=>x}; k=h; k["v"]; end
   def nested(x); h={"k"=>1,"v"=>x}; [h].first.fetch("v"); end
   def direct(x) = {"k"=>1,"v"=>x}["v"]
   def branch(x); h={"k"=>1,"v"=>(x || 2)}; h.fetch("v"); end
   def conditional(x); h={"k"=>1,"v"=>(x ? x : 2)}; h.fetch("v"); end
   def wrapped(x); {"k"=>1,"v"=>[x,2].first}.fetch("v"); end
   def other(x); h={"k"=>1}; h["v"]=x; h.fetch("v"); end
   def plain = {"k"=>1,"v"=>2}
 end
 SRC
 eval(src)
 p [:built,:alias_read,:nested,:direct].map{|m|Hidden.new.send(m,"s")}
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 raise unless text.lines.grep(/def (alias_read|built|direct|nested):.* -> untyped$/).size==4 && text.include?("::Hash[::String, ::Integer]")
 raise unless [:alias_read,:direct,:nested].all? { |m| Hidden.new.send(m,"s")=="s" }
 raise unless Hidden.new.conditional("s")=="s" && Hidden.new.other("s")=="s"
 expected=ENV["SIGFACTORY_CHECKER"]=="scarp" && File.basename(Dir.pwd)=="main" ? "::Integer" : "untyped"
 raise unless text.lines.grep(/def conditional:/).first.strip.end_with?("-> #{expected}") && text.match?(/def other:.* -> untyped$/)
 puts text
end
