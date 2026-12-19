require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
require "prism"
require "digest"
pins={"app/controllers/oauth/tokens_controller.rb"=>"4c152a7a555e9fdc18c2366db484480beb16b0bfe7f5157713b0dd256bbe7a76"}
pins.each{|path,sha|pin("#{app}/#{path}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","072bc093499cbcc9070142eaaa3395198600a2212ccc83f1a0dbe9e98a765df0"))
e,d=JSON.parse(pin("#{prior}/certificate.json","29295549efe10f3d3e63199f364acc20a82e823647cf3a61555cb7064d7d2c9f"))
raise unless e==d
files=Dir.chdir(app){Dir["test/**/*.rb"].sort}
suite=Digest::SHA256.hexdigest(files.map{|f|f+"\0"+Digest::SHA256.file("#{app}/#{f}").hexdigest}.join)
raise unless suite=="98e5898c4ca1fb68ffaba3ae8fbd9cffb2b190325df7f65087a49a6879d30bf3"
[83,456].each do |id|
  r=a.fetch(id-2)
  raise unless r["key"].last(2)==["raw_token","return"] && r["type"]=="::String?"
end
calls=[]
files.each do |file|
  parse=Prism.parse_file("#{app}/#{file}")
  raise file unless parse.success?
  todo=[parse.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless n.is_a?(Prism::CallNode) && n.name==:bearer_headers
    raise if n.receiver || n.block || (n.arguments && !n.arguments.arguments.one?)
    arg=n.arguments&.arguments&.first
    via=case arg
    when nil then :default
    when Prism::StringNode,Prism::InterpolatedStringNode then :literal
    when Prism::ConstantReadNode then :constant
    else
      case arg.slice
      when '@access_token' then :issued
      when 'body["access_token"]','tokens["access_token"]','exchanged' then :response
      when 'token'
        case file
        when /admin_scope_test/ then :issued
        when /read_only_token_access_test/ then :api_or_list
        else :constant_list
        end
      else raise arg.slice
      end
    end
    calls<<[file,n.location.start_line,via]
  end
end
raise calls.size.to_s unless calls.size==127
routes={762=>calls.map{|_,_,via|%i[issued response api_or_list].include?(via) ? ["::String","nil"] : ["::String"]}}
rules={762=>["::String?",83,456,1001,1002]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({
 rules:rules,pins:pins,suite:suite,calls:calls,routes:routes,
 premises:{1001=>"closed suite, reviewed token lists, default and interpolations are strings; raw_token contracts for API and issued tokens, no reassignment",
 1002=>"standard parsed token endpoint JSON, missing key nil, access_token from raw_token, no substituted response"},
 withdrawal:"revoke on suite, binding, serialization, endpoint or token reader drift"
}))
apply_overlay(prior,out,a,e,d,rules)
require_relative "check_branch_cover"
check_branch_cover(a,routes,out)
