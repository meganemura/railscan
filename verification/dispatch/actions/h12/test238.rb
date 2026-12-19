require "tmpdir"
require "fileutils"
require "open3"
require "rbconfig"
require "json"

root=ARGV.fetch(0)
Dir.mktmpdir do |dir|
  %w[app verify230.json holds233.json].each{|name|FileUtils.cp_r(File.join(root,name),dir)}
  run=->(hold="",fail_closed=false){
    out,err,status=Open3.capture3({"HOLD"=>hold},RbConfig.ruby,File.join(__dir__,"tail234.rb"),dir,"verify230")
    if fail_closed
      raise out if status.success? || !err.include?("stale source/report/holds")
      next
    end
    raise err unless status.success?
    proof=JSON.parse(File.read("#{dir}/tail234.json"))
    raise unless proof.fetch("held")==hold.split(",")
    proof.fetch("eligible").sort
  }
  all=run.call
  raise unless all.size==3
  %w[closed_hosts stable_lookup ordinary_control].each{|dep|raise unless run.call(dep).empty?}
  raise unless run.call("IO.write")==all.last(1)
  raise unless run.call("Kernel.system.exception")==all.first(2)
  raise unless run.call("::FetchEmailBlocklistJob#write_blocklist")==all.drop(1)
  raise unless run.call("::FetchIanaTldsJob#write_iana_tlds")==[all.first,all.last]
  file="#{dir}/app/jobs/fetch_iana_tlds_job.rb"
  orig=File.read(file)
  File.write(file,orig.sub("File.write","Fake.write"))
  run.call("",true)
  File.write(file,orig)
  File.write("#{dir}/app/extra.rb","class ResticJob; def system(*) = 1; end")
  run.call("",true)
  File.unlink("#{dir}/app/extra.rb")
  File.open("#{dir}/verify230.json","a"){|f|f<<" "}
  run.call("",true)
  puts "three returns, seven withdrawals, three stale input refusals"
end
