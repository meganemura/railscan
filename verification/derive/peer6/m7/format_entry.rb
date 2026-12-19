require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/oauth/device_grant.rb"=>"8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52",
"app/models/oauth/scoped.rb"=>"27308822b1faade4f9d91ae333a53496ef9cc4d5fd04e87111f072ecb38b1053",
"app/controllers/oauth/device_authorizations_controller.rb"=>"8c8184e460ec207d94d3972e8e4180aecd76f7df5060a70c5f86203fa9f0681a",
"db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","4a159f94c42f789a1d65436842cc3f3b6855a3e3a0d47e28fffde58a73ef3431"))
e,d=JSON.parse(pin("#{prior}/certificate.json","55edbe7155a77eb190bb1b223ff9fa8cd318cc4f0943b950c6530bbb7a8e4e7a"))
raise unless e==d && [615,624,627,736].map{|i|a.fetch(i-2)["type"]}==%w[::String? ::String ::String ::String]
log,ok=Open3.capture2e("lean",File.join(__dir__,"FormatEntry.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
rules={623=>["::String",615,627,1001],626=>["::String",736,1002]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"only persisted non-null string user_code or stable truthy raw_approval_code. String range access may yield nil",
  1002=>"only default FULL string or normal normalize_scope result"},
  withdrawal:"revoke on unsaved objects, reassignment, changed callers or dispatch; interpolation contract conditional"}))
apply_overlay(prior,out,a,e,d,rules)
