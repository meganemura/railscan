require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/models/demo_content.rb"=>"e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
gemdir=ARGV.fetch(3)
pin("#{gemdir}/parsed.rb","44786119da10fd03cb9d984c51500da4105b65d9186eb85a92948ee5899983ff")
pin("#{gemdir}/parser.rb","df632979da810badd7cd489000b09c3025c2bdd0eca53257fb3381e458eb3838")
a=JSON.parse(pin("#{prior}/decoded.json","038d3eeeebc61884f9c34bd8cfc38bc819b5b4e80c45b792fd0d25aafa412171"))
e,d=JSON.parse(pin("#{prior}/certificate.json","2b81aed097fb6a56ad02a85d4b557a33863ca8e4be544e5334adca5e5e2d384a"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"ParseEntry.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
type="::FrontMatterParser::Parsed"
rules=[269,274].to_h{|i|[i,[type,1001]]}
raise unless rules.keys.map{|i|a.fetch(i-2)["key"]}.sort==%w[load_markdown_page load_section].map{|n|["::DemoContent","true",n,"front_matter"]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"front_matter_parser 1.0.1 parse_file via File.open and Parser#call returns Parsed on normal exit, unchanged local, only two private calls"},
  withdrawal:"invalidate on caller, gem, constructor or dispatch change; no global content or [] bound"}))
apply_overlay(prior,out,a,e,d,rules)
File.write("#{out}/sig/front_matter_parser/parsed.rbs","class #{type}\nend\n",mode:"wx")
