# Requires only the three-file authentication batch plus this follow-up.
require "tmpdir"
require "rbconfig"
require "json"
require "fileutils"
root,full,out=ARGV
raise if File.exist?(out) || File.exist?(out+".json")
Dir.mktmpdir do |tmp|
  a,b,c=%w[batch state chain].map { |name| File.join(tmp,name) }
  system(RbConfig.ruby,__dir__+"/wb_auth_batch.rb",root,full,a,exception:true)
  FileUtils.mkdir_p(a+"/oauth")
  %w[access_token scoped].each { FileUtils.cp(full+"/sig/sigfactory/oauth/"+_1+".rbs",a+"/oauth") }
  system(RbConfig.ruby,__dir__+"/wb_auth_state.rb",root,full,a,b,exception:true)
  system(RbConfig.ruby,__dir__+"/wb_auth_chain.rb",root,full,b,c,exception:true)
  stages=[a,b,c].map { JSON.parse(File.read(_1+".json")) }
  raise unless stages.map { _1["boot"] }.uniq.one? && stages.all? { !_1["verified"] && !_1["rename"] }
  FileUtils.mkdir_p(out)
  %w[authentication.rbs authentication _inquiry_contract.rbs].each do |file|
    FileUtils.cp_r(c+"/"+file,out) if File.exist?(c+"/"+file)
  end
  File.write(out+".json",JSON.generate({stages:,verified:false,rename:false}))
end
