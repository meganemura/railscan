require "json"
require "tmpdir"
require "rbconfig"
paths=ARGV
raise unless paths.size==8
Dir.mktmpdir do |dir|
  run=lambda do |args|
    system(RbConfig.ruby,File.join(__dir__,"wb_join_calls.rb"),dir+"/result",*args,err:File::NULL)
  end
  raise unless run.call(paths)
  changed=JSON.parse(File.read(dir+"/result"))["changes"]
  key=changed.first.first
  %w[missing error owner type].each do |what|
    data=JSON.parse(File.read(paths.last))
    calls=data["files"].find{|f|f["path"]==key.first}["calls"]
    row=calls.find{|r|r.values_at("start","end","method_name")==key.drop(1)}
    case what
    when "missing" then calls.delete(row)
    when "error" then row["kind"]="error"
    when "owner" then row["method_decls"]=["::Other#unknown"]
    when "type" then row["return_type"]="untyped"
    end
    File.write(dir+"/changed",JSON.generate(data))
    raise what if run.call(paths.take(7)+[dir+"/changed"])
  end
end
puts "four inconsistent reports rejected"
