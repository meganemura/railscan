require_relative "mint_replay"
require_relative "overlay"
require "fileutils"
require "open3"
app,prior,out=ARGV
pins={"#{app}/Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
      "#{app}/app/models/embed_provider.rb"=>"8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec",
      "#{app}/app/models/html_scrubber.rb"=>"27ff4884f8494ca26bd2970033dfbc56096e118d23d3d4b7b8f57f0bbb02ae84"}
apis={"rails-html-sanitizer"=>["1.7.2","lib/rails/html/scrubbers.rb","c072ce989ec18761dfb0f0b45efd92637469a8d60ede9a817faae1713571cd43"],
      "loofah"=>["2.25.3","lib/loofah/html5/scrub.rb","f7088eac7480b599f032de83c8090cfbfa342dbc045b7c4f83deacd813914b46"],
      "nokogiri"=>["1.19.5","ext/nokogiri/xml_node.c","f1a0b39027cbe4b50d36c454ecbc2952faaf252d347b9d0f9fa920e6dc36a08d"]}
apis.each{|gem,(version,path,hash)|pin(File.join(Gem::Specification.find_by_name(gem,version).full_gem_path,path),hash)}
pins.each{|f,h|pin(f,h)}
a=JSON.parse(pin("#{prior}/decoded.json","ae009f72e5efc2f0ded0a282dc52dd7e1936760fc98179437a99985a4d31c618"))
e,d=JSON.parse(pin("#{prior}/certificate.json","c3480484e56d8ecbe1ba92ddf08017241128ab40fa3ce8fb1ab90c57664d40e6"))
raise unless e==d
facts={321=>"::EmbedProvider::Resolution",303=>"::Array[::EmbedProvider]",313=>"::EmbedProvider?",311=>"bool",304=>"bool"}
facts.each{|i,t|raise unless a.fetch(i-2)["type"]==t}
log,ok=Open3.capture2e("lean",File.join(__dir__,"Providers.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
node="::Nokogiri::XML::Node"
attrs="::Array[::Nokogiri::XML::Attr]"
premises={1001=>"stock scrubber callbacks only, initialized tags and attributes, stable super dispatch",
  1002=>"native attribute_nodes returns separate array of Attr; attribute deletion does not replace array members",
  1003=>"attribute names String, style absent or Crass stringify String, normal each without break",
  1004=>"closed resolution writer, providers frozen and complete, standard Struct/find/boolean tests"}
rules={337=>[node,1001],333=>[node,337],334=>["bool",333,311,304,1001,1004],
  335=>[node,337],336=>[attrs,335,1002,1003],339=>["::String",1001,1003],
  340=>["bool",339,1001],341=>[node,337],
  342=>["(#{attrs} | ::String | nil)",341,311,313,1001,1002,1003,1004]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,apis:apis,facts:facts,
  upstream:{303=>[321],311=>[321],313=>[303],304=>[313]},premises:premises,rules:rules,
  withdrawal:"discard overlay if dependency changes; manual source mapping; no sanitizer behavior claim"}))
apply_overlay(prior,out,a,e,d,rules)
