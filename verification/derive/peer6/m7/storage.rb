require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408",
"app/controllers/concerns/active_storage_authorization.rb"=>"fbc097f85b64b008f39a6011f274a8f9172f46c6ff6829fc745757bfb721c9a7",
"config/initializers/active_storage_authentication.rb"=>"3d0c5a518336976236f0160698942f1e36b206e030b8a3e8eaebd2b7ec8c82b4",
"app/models/session.rb"=>"030b372dd294692280946880335a43f58f82a420d5589aa9d7dbb40519185ba2",
"app/models/api_token.rb"=>"b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8",
"app/models/oauth/access_token.rb"=>"697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
schema=File.read("#{app}/db/schema.rb")
raise unless schema.include?(%q{create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false}) && schema.include?(%q{add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"})
a=JSON.parse(pin("#{prior}/decoded.json","5e2d0ce8c02848a4c20ae24548d28f51cf2929c71df8d469cbb8393849aa4c64"))
e,d=JSON.parse(pin("#{prior}/certificate.json","b5c2a54d04ffba92c7dc3100da627078f8949b67f290f6ac8bef79d56dea1727"))
raise unless e==d
%w[session api_token oauth/access_token].each do |path|
  types=File.readlines("#{prior}/sig/#{path}.rbs").grep(/def user: /).map(&:strip)
  raise unless types.include?("%a{pure} def user: () -> ::User?")
end
log,ok=Open3.capture2e("lean",File.join(__dir__,"StorageEntry.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
blob="::ActiveStorage::Blob"
rules={76=>["#{blob}?",1001],79=>["#{blob}?",76,1001],77=>[blob,79,1002],
       81=>["::User?",147,149,150,1003],80=>["bool",78,1004]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"redirect @blob Blob or absent; disk override find_by nullable; callback-only entries",
  1002=>"nil not present; closed recursion and variant blob foreign key integrity",
  1003=>"ordinary token fallback and session lookup, fixed belongs_to user dispatch on selected credential",
  1004=>"ordinary boolean present? and Array#any?; block returns normally or raises"},
  withdrawal:"invalidate on caller, boot, FK, dispatch or source change; orphan variants invalidate 77; manual IR mapping"}))
apply_overlay(prior,out,a,e,d,rules)
