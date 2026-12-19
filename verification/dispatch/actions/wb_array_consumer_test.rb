require "json"
require "tmpdir"
command=[RbConfig.ruby,File.join(__dir__,"wb_array_consumer.rb")]
Dir.mktmpdir do |dir|
  out=dir+"/result"
  {""=>[3,3],"171"=>[0,0],"177"=>[2,2],"191"=>[2,2],"string"=>[3,1],"record"=>[3,2],"mutation"=>[0,0]}.each do |dep,expected|
    raise unless system({"HOLD"=>dep},*command,*ARGV,out,out:File::NULL)
    rows=JSON.parse(File.read(out)).fetch("rows")
    raise dep unless %w[yield_type normal_result].map{|k|rows.count{|r|r[k]}}==expected
  end
  %w[bound required_owner].each do |field|
    e=JSON.parse(File.read(ARGV[3]))
    e["facts"].first[field]="::String"
    File.write(dir+"/bad",JSON.generate(e))
    bad=ARGV.dup
    bad[3]=dir+"/bad"
    raise if system(*command,*bad,dir+"/unexpected",out:File::NULL,err:File::NULL)
    raise if File.exist?(dir+"/unexpected")
  end
end
