require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/action_text/markdown/uploads_controller.rb"=>"cb85f54e055402fdaccecab530dc03c5711c984d9a458203fb25ba71a9063c7c",
"app/models/leafable.rb"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","26951aff04a109594373dd0cf7bf66d5b9a3bb3563bea2c3fa433a0f67ad6357"))
e,d=JSON.parse(pin("#{prior}/certificate.json","0d1821b1e7bcecb845625783ff8846235b4ee4fe4fae4c221b3f12c4cb7d0639"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"UploadExit.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
rules={47=>["true",1001],48=>["::Book?",407,1002],50=>["true",47,1003]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"Current.set forwards block; zero-arg adaptation; head returns true on normal exit",
  1002=>"fixed polymorphic targets, ordinary try, all reachable owning_book sends use Leafable or return Book/nil",
  1003=>"both expires_in paths fall through to same private redirect method on normal show exit"},
  withdrawal:"invalidate on boot, target, controller or API changes; manual dispatch and IR mapping"}))
apply_overlay(prior,out,a,e,d,rules)
