require "tmpdir"
require "json"
require "digest"
Dir.mktmpdir do |dir|
  {"agenda"=>[true,true,true],"inverse_of"=>[true,false,true],
   "role_stable"=>[false,false,false],"no_delete"=>[true,false,false],
   "closed_writers"=>[true,true,false],"iteration_stable"=>[true,true,false],
   "target_visible"=>[true,true,false]}.each do |hold,expected|
    out=File.join(dir,hold)
    raise unless system({"CLOSED_ROWS"=>"1","HOLD"=>hold=="agenda" ? "" : hold},Gem.ruby,
      File.join(__dir__,"wb_fresh_path.rb"),*ARGV,out)
    raise hold unless JSON.parse(File.read(out+".json")).values_at("result","emit","scoped")==expected
    if hold=="agenda"
      raise unless Digest::SHA256.file(out+"/demo_content.rbs").hexdigest=="6edc6aabcaa39abc3eee1f80150f775ab92149b3f3464ebed3047625b9a02a79"
    end
  end
end
