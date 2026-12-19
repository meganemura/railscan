require "test_helper"
Dir.mktmpdir do |root|
 Dir.mkdir("#{root}/lib")
 File.write("#{root}/t.gemspec","Gem::Specification.new { |s| s.name = 't' }")
 src=<<~SRC
 class Hidden
   attr_reader :label
   def initialize; @label = "ok"; end
   def self.blank = allocate
   def read = @label
 end
 SRC
 eval(src)
 p [Hidden.blank.label,Hidden.blank.read]
 File.write("#{root}/lib/t.rb",src)
 raise unless Shop.sigfactory(root,"init").first==0
 File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
 raise unless Shop.sigfactory(root,"rbs").first==0
 text=File.read("#{root}/sig/sigfactory/hidden.rbs")
 raise unless Hidden.blank.read.nil? && Hidden.blank.label.nil?
 raise unless text.lines.grep(/@label:|def (label|read):/).count { |line| line.include?("::String") && line.include?("nil")==%w[h14b candidate handles].include?(File.basename(Dir.pwd)) }==3
 puts text
end
