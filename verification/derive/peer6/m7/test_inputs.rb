require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"config/application.rb"=>"cb75610b42ef8e1a0b1b49b7d455f6f5ed0d89e63dcb397596c9d2148f094ca5",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
tests=Dir.chdir(app) do
  Dir["test/**/*.rb"].sort.to_h{|f|[f,Digest::SHA256.file(f).hexdigest]}
end
manifest=Digest::SHA256.hexdigest(tests.map{|path,sha|"#{sha}  #{path}\n"}.join)
raise manifest unless manifest=="a0ff2ebefff2b4bef657639116e6c1695ff799a8a06ca78ee12c2f40f9749a68"
a=JSON.parse(pin("#{prior}/decoded.json","798bb22475f0af909ecc5434f5a96684b579b25cef47540cdbf119cf5651c045"))
e,d=JSON.parse(pin("#{prior}/certificate.json","0f7b8efee37fa4a0275f7046ddac89b46c4057f703cf83eea2b8b0e221f5d337"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"TestInputs.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
rules={761=>["::Hash[::String, ::String]",1001],765=>["::String?",1002],
  764=>["::String?",1002],763=>["::String?",764,1003],
  872=>["true",1004],873=>["::Symbol",1005],874=>["true",1004],
  890=>["{ with: ::String }",1006],891=>["::String",1006],
  893=>["::String",1006],894=>["::String",1006],895=>["true",1007]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,test_manifest:manifest,
  premises:{1001=>"header literal with string interpolation",1002=>"string defaults and explicit strings/nil; restored environment pair strings or nil",
  1003=>"normal assignment returns RHS",1004=>"Minitest 6.0.6 assert and Rails assert_not return true on success",
  1005=>"only fixture symbols including approve_code and approved_code forwarding, non-system tests",
  1006=>"system test dispatch, string literals and password default, positional-only trailing keyword hash",
  1007=>"Capybara 3.40.0 assert_selector forwards successful _verify_selector_result"},
  withdrawal:"test only; invalidate on calls, boot, lock, framework or driver dispatch change; no execute_script result assumed"}))
apply_overlay(prior,out,a,e,d,rules)
