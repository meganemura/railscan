require "tmpdir"
require "json"
require "rbconfig"
class WriterProbe
  def field=(value)
    :override
  end
end
obj=WriterProbe.new
input=Object.new
raise unless (obj.field=input).equal?(input)
raise unless obj.public_send(:field=,input)==:override
Dir.mktmpdir do |tmp|
  {"none"=>%w[Leaf Edit],"Leaf.writer"=>%w[Edit],"Edit.leafable_class.dispatch"=>%w[Leaf],
   "standard_new"=>[],"singular_replace"=>[],"Leaf.id_reader"=>%w[Leaf Edit]}.each do |hold,expected|
    out=File.join(tmp,hold)
    raise unless system({"HOLD"=>hold},RbConfig.ruby,File.join(__dir__,"wb_role_build.rb"),*ARGV,out)
    raise hold unless JSON.parse(File.read(out+".build")).fetch("builders").keys==expected
    %w[Leaf Edit].each do |name|
      line=File.readlines(out+"/"+name.downcase+".rbs").find{|l|l.start_with?("  def build_leafable:")}
      raise hold unless line.end_with?(expected.include?(name) ? "-> (::Page | ::Section | ::Picture)\n" : "-> untyped\n")
    end
  end
end
puts "verified six builder premise sets and assignment contrast"
