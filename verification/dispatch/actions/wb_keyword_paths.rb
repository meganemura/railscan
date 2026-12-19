# Conditional on normal Rails action dispatch. Test callers are outside the
# two call reports and must be checked independently.
require "json"
require "prism"
require "digest"
require "rbs"
require "tmpdir"
root,full,base,out=ARGV
facts=JSON.parse(File.read(full+"/facts.json"))
files=%w[app/controllers/oauth/authorizations_controller.rb app/models/oauth/authorization_code.rb
 app/models/oauth/client.rb app/models/oauth/pkce.rb test/models/oauth/client_test.rb
 test/models/oauth/authorization_code_test.rb test/fixtures/oauth/clients.yml]
sources=files.to_h{|f|[f,File.read(File.join(root,f))]}
raise unless Digest::SHA256.hexdigest(sources.values.join)=="e8940718e0d4a4e74c45f243c3e081ff568416b96b4348a7c5f32bf24259fd1a"
controller=facts.fetch("controllers").find{|c|c["name"]=="::Oauth::AuthorizationsController"}
callbacks=controller.fetch("callbacks").select{|c|%w[set_client validate_authorization_request].include?(c["method"])}
raise unless callbacks.map{|c|c["method"]}==%w[set_client validate_authorization_request]
raise unless callbacks.all?{|c|!c["conditional"] && !c["only"] && !c["except"].include?("create")}
edges=Dir.mktmpdir do |tmp|
  # Reuse the existing Prism inventory without emitting its trial rules.
  Dir.mkdir(tmp+"/empty")
  system({"HOLD"=>"all"},RbConfig.ruby,__dir__+"/wb_request_chain.rb",root,full,tmp+"/empty",tmp+"/scan",exception:true)
  JSON.parse(File.read(tmp+"/scan.json")).fetch("edges").select{|e|e[2]=="generate!"}
end
entries=[[0,31,nil],[5,8,"claude"],[4,16,"claude"],[4,33,"cursor"],[4,69,"claude"]]
raise unless entries.map{|i,l,_|[files[i],l]}.sort==edges.map{|e|e.take(2)}.sort
common=%w[closed_entries class_lookup]
paths=entries.map do |index,line,fixture|
  file=files.fetch(index)
  call=Prism.parse(sources.fetch(file)).value.breadth_first_search{|n|Prism::CallNode===n && n.name==:generate! && n.location.start_line==line}
  args=call.arguments.arguments.first.elements.to_h{|e|[e.key.unescaped,e.value]}
  if fixture
    # Only read the two audited literal arrays, never evaluate fixture ERB.
    raw=sources.fetch(files.last)[/^#{fixture}:\n(?:  .*\n)*?  redirect_uris: (\[.*\])$/,1]
    first=JSON.parse(raw).first
    raise unless first.is_a?(String) && args["redirect_uri"].slice.end_with?(".redirect_uris.first")
    raise unless args["code_challenge"].name==:challenge_for
    redirect=%W[fixture_#{fixture} fixture_isolation array_first]
    challenge=%w[challenge_for base64_result]
  else
    raise unless args["redirect_uri"].slice=="@redirect_uri" && args["code_challenge"].slice=="params[:code_challenge]"
    prefix=%w[action_entry performed_halts stable_params]
    redirect=prefix+%w[set_client stable_ivar registered_strings ordinary_equality loopback_guard]
    challenge=prefix+%w[validate_authorization_request valid_challenge refusal_performs]
  end
  {file:file,line:line,fixture:fixture,requires:{"redirect_uri"=>common+redirect,"code_challenge"=>common+challenge}}
end
src=File.read(File.join(base,"oauth/authorization_code.rbs"))
raise unless Digest::SHA256.hexdigest(src)=="a312f323603c29ae8e58aa07974712f2a468123617d3122bace6ec603798173b"
rules=paths.first[:requires].keys.to_h{|k|[k,paths.flat_map{|p|p[:requires][k]}.uniq]}
hold=ENV.fetch("HOLD","").split(",")
rules.each do |key,deps|
  next unless (hold & deps).empty?
  raise unless src.sub!(/^  def self\.generate!: .*$/){|line|line.sub("#{key}: untyped","#{key}: ::String") || raise}
end
RBS::Parser.parse_signature(src)
File.write(out,src)
File.write(out+".json",JSON.pretty_generate({paths:,rules:,callbacks:,hold:,pins:sources.transform_values{|s|Digest::SHA256.hexdigest(s)},
 assumptions:["no unindexed alias, delegated or external callers","ordinary immutable request values and equality",
 "loaded client lists contain only strings","test fixture first entries preserved","no callback skips, rescue continuation or later mutation"],
 verified:false,rename:false}))
