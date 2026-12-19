require "json"
require "tmpdir"
Dir.mktmpdir do |dir|
  run=[RbConfig.ruby,File.join(__dir__,"wb_exit_join.rb")]
  path=dir+"/result"
  {"none"=>[true,true],"producer"=>[false,false],"stable"=>[true,false],
   "download_from"=>[true,false],"public_addresses"=>[false,false],"equality"=>[true,false]}.each do |dep,expected|
    raise unless system({"HOLD"=>dep},*run,*ARGV,path)
    row=JSON.parse(File.read(path))
    raise unless [!!row["candidate"],!!row["normal_method_result"]]==expected
  end
  bad=ARGV.dup
  bad[3]=dir+"/proof"
  File.write(bad[3],JSON.generate(JSON.parse(File.read(ARGV[3])).merge("normal_result"=>"::Integer")))
  raise if system(*run,*bad,dir+"/bad",err:File::NULL)
  report=JSON.parse(File.read(ARGV[4]))
  calls=report["files"].find{|r|r["path"]=="app/models/oauth/client_metadata_document.rb"}["calls"]
  calls<<calls.find{|r|r["method_name"]=="download_from"}
  bad=ARGV.dup
  bad[4]=dir+"/duplicate"
  File.write(bad[4],JSON.generate(report))
  raise unless system(*run,*bad,path)
  row=JSON.parse(File.read(path))
  raise unless row["candidate"] && !row["normal_method_result"]
end
