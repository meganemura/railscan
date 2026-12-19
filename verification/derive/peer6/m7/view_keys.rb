require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/helpers/translations_helper.rb"=>"b8695823cf1f6acded0eb873b178e41594a2241a5f557ed63c56fd9865f90f93",
"app/helpers/turbo_stream_actions_helper.rb"=>"8abd77208afff58bf73eea2f2a927d01ee731279ba07374dfc703ef815a45239",
"app/helpers/version_helper.rb"=>"8c74c77373c740ba5da329c3539b8c58cec52b1cf6c9218df72b7ea96f334055",
"app/controllers/leafables_controller.rb"=>"613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "prism"
a=JSON.parse(pin("#{prior}/decoded.json","212ddc9c14fadbf52f56677760edf41172b0383be55187fd959eb408c540c683"))
e,d=JSON.parse(pin("#{prior}/certificate.json","e1ceaf1b6c6d51589371d6bb06addca4331dfb0063376a67514cd05d05e82b81"))
raise unless e==d && a.fetch(156)["type"]=="::Leaf"
keys,calls=Dir.chdir(app) do
  node=Prism.parse_file("app/helpers/translations_helper.rb")
  raise unless node.success?
  table=node.value.statements.body.first.body.body.first
  raise unless table.name==:TRANSLATIONS
  names=table.value.elements.map{|pair|raise unless pair.key.is_a?(Prism::SymbolNode) && pair.value.is_a?(Prism::HashNode);pair.key.unescaped}
  views=Dir["app/views/**/*"].select{|f|File.file?(f) && File.read(f).b.match?(/translation_button|translations_for|scroll_into_view/)}.sort
  manifest=views.map{|f|"#{Digest::SHA256.file(f).hexdigest}  #{f}\n"}.join
  raise unless Digest::SHA256.hexdigest(manifest)=="7b0654ff30e597136ba333db327678496a019f623c95fdfdb4874340a38286ac"
  views.each{|f|pins[f]=Digest::SHA256.file(f).hexdigest}
  text=views.map{|f|File.read(f)}.join("\n")
  sites=text.scan(/translation_button\(:(\w+)\)/).flatten
  raise unless sites.size==text.scan(/translation_button|translations_for/).size
  raise unless text.scan(/scroll_into_view.*/)==["scroll_into_view @leaf, animation: :wiggle %>"]
  p [names.size,sites.size,sites.uniq.size]
  [names.sort,sites.uniq.sort]
end
Dir.mkdir(out)
file="#{out}/keys.json"
File.write(file,JSON.generate([keys,calls]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"ViewKeys.lean"),file)
raise log unless ok.success? && !log.include?("sorryAx")
key=log.lines.last.strip
html="::ActiveSupport::SafeBuffer"
rules={897=>[key,1001],899=>[key,897],898=>[html,1002],896=>[html,898,1002],
       900=>[":wiggle | nil",1003],901=>["::Leaf",158,1003],902=>[html,1002,1003],944=>[html,1002]}
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  premises:{1001=>"closed template calls and exact symbol forwarding, stable translation table",
  1002=>"Rails tag helpers return SafeBuffer on normal exits, no block escape",
  1003=>"Turbo Rails 2.0.11 tag dispatch; create keeps press result in @leaf; default animation nil"},
  withdrawal:"invalidate on new callers, view, dispatch or boot changes; manual IR mapping"}))
apply_overlay(prior,out,a,e,d,rules)
