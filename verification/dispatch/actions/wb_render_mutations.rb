# Fault injection after digest checks in the offline experiment only.
require "tmpdir"
require "open3"
source=File.read(File.join(__dir__,"wb_render_inputs.rb"))
anchor="lookup={}"
raise unless source.include?(anchor)
Dir.mktmpdir do |dir|
  [
    'facts["templates"].reject!{|t| t["path"].end_with?("pages/edit.html.erb")}',
    'facts["templates"].each{|t| t["code"]&.gsub!("checked: true","checked: nil")}',
    'facts["views"].each{|v| v["helpers"].delete("LeavesHelper")}',
    'facts["templates"] << facts["templates"].find{|t| t["path"].end_with?("pages/edit.html.erb")}'
  ].each_with_index do |mutation,i|
    path=dir+"/case.rb"
    File.write(path,source.sub(anchor){mutation+"\n"+anchor})
    _,err,status=Open3.capture3(RbConfig.ruby,path,*ARGV,dir+"/result")
    raise err unless !status.success? && err.include?("unhandled exception") && !File.exist?(dir+"/result")
    puts "held #{i}"
  end
end
