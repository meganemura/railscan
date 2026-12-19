require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"test/application_system_test_case.rb"=>"fca53caf75d179ca36cb34111b6dc96631ae467a1017f67a535b94b461a9975d",
"test/test_helpers/system_test_helper.rb"=>"865ae8a5700cd3cae2330e9a8862c1cca96895375f9df68b972daea7aa8ff437",
"test/system/edit_page_test.rb"=>"1e0ee4b6904eb0b691989b4fec8e9d41ccd9d2a01b3d080466bf4c3257f1acb6",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
libs={
"javascript_helper.rb"=>"ca7bf07e8aa6c27b22043083e2f9d8b26e3fe0150e876082743d20f0e67c2fe0",
"sel_bridge.rb"=>"4b3092493a55f4d8c1fca381e4588ab0e0d4dca2b05379dbdeac7b128cdfcd3a",
"sel_driver.rb"=>"1f73c9000c748374b0005d6ab7ac4a380226f6481e390456e4451821a716d5e0",
"cap_driver.rb"=>"27a434dbe19709a130afd5ea7d981db84b6e9a2f97cfc4dc204ec1271d5bb1fe",
"cap_session.rb"=>"4c71351eeaf1def32b02aad689e5f0d63b219edd15fe0db36672f9477812a62f",
"cap_dsl.rb"=>"579237245a9e64fb143c6d96dc26cf8d1868491c782cdb7830103bb93453dffc",
}
libs.each{|file,sha|pin("#{ARGV.fetch(3)}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","6a99d1886f40f2d56943d79b9dec1091bd9db1d6e554f63e6b664be02a1ad19c"))
e,d=JSON.parse(pin("#{prior}/certificate.json","ddcf585308b0dcf8397a13196cf0094540bec5e3b7b7052ed3381c6e3177af3e"))
raise unless e==d
log,ok=Open3.capture2e("lean","#{__dir__}/EditorExit.lean")
puts log
raise unless ok.success? && !log.include?("sorryAx")
rules={892=>["nil",890,891,1001,1002]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({
  rules:rules,pins:pins,libs:libs,
  premises:{1001=>"closed caller page[body], hash content stringified and escaped; two statements, no explicit return",
    1002=>"standard synchronous Selenium WebDriver maps undefined to null, JSON nil; unwrap and Capybara delegation preserve nil"},
  withdrawal:"revoke if input interpolation, driver, response translation or wrappers change"
}))
apply_overlay(prior,out,a,e,d,rules)
require_relative "check_branch_cover"
check_branch_cover(a,{892=>[["nil"]]},out)
