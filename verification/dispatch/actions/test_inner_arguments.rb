require "json"
require "tmpdir"
require "rbconfig"

Dir.mktmpdir do |dir|
  {""=>6,"truth"=>5,"keywords"=>5,"default"=>5,"string"=>2,
   "truth,keywords,default,string"=>0}.each do |held,expected|
    out=dir+"/edges.json"
    raise unless system({"HOLD"=>held},RbConfig.ruby,__dir__+"/wb_inner_arguments.rb",*ARGV,out)
    edges=JSON.parse(File.read(out)).fetch("edges")
    raise unless edges.size==6 && edges.count { |e| e["conditional_result"] }==expected
    if held=="string"
      raise unless edges.count { |e| e["argument"] }==4
    end
  end
end
# Keyword value compatibility does not close the key set.
def sink(only:)
  only
end
raise unless sink(**{only:[:x]})==[:x]
begin
  sink(**{other:[:x]})
  raise
rescue ArgumentError
end
