require_relative "mint_replay"
require "open3"
require "fileutils"
app,prior,out=ARGV
log,ok=Open3.capture2e("lean",File.join(__dir__,"SearchFlow.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
pins={"models/leaf/searchable"=>"c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47",
      "models/leaf"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
      "models/book"=>"d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329",
      "controllers/books/searches_controller"=>"9109a898a95ddef7c24ab2753b599fa30af6b3d93a198f2bb69ce30be9c90b0b"}
pins.each{|name,sha|pin("#{app}/app/#{name}.rb",sha)}
leaf=pin("#{prior}/sig/leaf.rbs","25a20b9349fc61ca75a5f0b7e5a0cc9768862dd0defe238693c23f9a0d0bc89d")
rows=JSON.parse(pin("#{prior}/decoded.json","912eba8dc197256fa7de930fc3ca92f7eb45595091745be33205972f0d08ae20"))
expected,decoded=JSON.parse(pin("#{prior}/certificate.json","90ee5015b571394f6904b69927d36c22633094b1a856f521f0f01f3ccff514f4"))
raise unless expected==decoded
read=lambda{|i|rows.fetch(i-2).fetch("type")}
rel=read.call(402)
raise unless rel==read.call(404) && leaf.include?("def favoring_title: (*untyped, **untyped) -> #{rel}")
raise unless read.call(400)=="::String?" && read.call(393)=="::Array[::String]"
rules={195=>[rel,402,:book_leaves,:active,:favoring_title,:limit,:assignment],
       385=>[read.call(393),400,404,:optional_pick,393,:empty_join],
       405=>[read.call(400).delete_suffix("?"),400,:both_truthy_sites]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,rules:rules,
  assumptions:["same boot, association model and dispatch; scopes and limit preserve relation",
    "scalar or missing request terms, SQLite highlight String or nil, stock Array",
    "closed with_search_results_for callers, no writes between guard and use",
    "manual mapping to SearchFlow.records and exits, no forwarding copies counted"],
  withdrawal:"drop overlay on source, caller inventory, API or dependency change"}))
require_relative "overlay"
apply_overlay(prior,out,rows,expected,decoded,rules)
