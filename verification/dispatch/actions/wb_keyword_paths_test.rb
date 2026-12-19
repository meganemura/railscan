require "tmpdir"
require "json"
require "rbconfig"
root,full,original=ARGV
Dir.mktmpdir do |dir|
  base=dir+"/base"
  Dir.mkdir(base)
  Dir.mkdir(base+"/oauth")
  File.write(base+"/oauth/authorization_code.rbs",File.read(original))
  {"closed_entries"=>[false,false],"stable_params"=>[false,false],"fixture_cursor"=>[false,true],
   "valid_challenge"=>[true,false],"fixture_isolation,base64_result"=>[false,false],
   "set_client"=>[false,true],"refusal_performs"=>[true,false],""=>[true,true]}.each do |hold,expected|
    path=dir+"/test.rbs"
    system({"HOLD"=>hold},RbConfig.ruby,__dir__+"/wb_keyword_paths.rb",root,full,base,path,exception:true)
    signature=File.readlines(path).find{|l|l.start_with?("  def self.generate!:")}
    raise hold unless %w[redirect_uri code_challenge].map{|key|signature.include?("#{key}: ::String")}==expected
    raise unless File.read(path)==File.read(original) if hold=="closed_entries"
  end
end
# Minimal models of bypass, stale reads and empty test data.
def enters(value, performed:, halt:, rewrite:false)
  valid=value.is_a?(String)
  return :stopped if !valid && performed && halt
  rewrite ? nil : value
end
raise unless enters(nil,performed:true,halt:true)==:stopped
raise unless enters(nil,performed:true,halt:false).nil?
raise unless enters("value",performed:true,halt:true,rewrite:true).nil?
raise unless [].first.nil?
