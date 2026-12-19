require "tmpdir"
require "rbconfig"
require "json"
Dir.mktmpdir do |dir|
  {"none"=>[18,true,true],"enum_factory"=>[0,false,false],
   "Book.themes.lookup"=>[15,false,false],"Book::ActiveRecord_Relation.themes.forward"=>[17,true,true],
   "Book.themes.completed"=>[18,false,false],"standard_index_by"=>[18,false,false],"array_each"=>[18,true,false]}.each do |key,expected|
    out=File.join(dir,key)
    raise unless system({"HOLD"=>key},RbConfig.ruby,File.join(__dir__,"wb_enum_maps.rb"),*ARGV,out)
    data=JSON.parse(File.read(out+".json"))
    site=data.fetch("sites").fetch(0)
    got=[data.fetch("rows").count{|r|r["type"]!="untyped"},!!site["keys"],!!site["block_input"]]
    raise [key,got].inspect unless got==expected
  end
end
puts "seven dependency sets verified"
