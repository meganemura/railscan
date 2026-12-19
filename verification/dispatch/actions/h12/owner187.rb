require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
pins={"models/story"=>"5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa",
"models/mod_note"=>"71e26e211122c62b944fd5d33536b8c75dda5075c195e1145714a93a83524edd",
"controllers/stories_controller"=>"cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd",
"controllers/concerns/authenticatable"=>"31646e24fc3a68696741d4a344399d7658041f74fe6ae6bb5cd7add331e40917",
"controllers/application_controller"=>"cd11c4accf4865e0fed0b2de6527d69c8a3235f90d0754e35d965565e3fbf09c"}
raise unless pins.all?{|k,v|Digest::SHA256.file("#{root}/app/#{k}.rb").hexdigest==v}
sig="#{root}/sig/sigfactory"
body=File.read("tmp/pre187.rbs")
overlay=File.read("#{sig}/story.rbs")[/^interface ::Story::_Unsaved\n.*?^end$/m]
raise unless overlay&.include?("def user: () -> ::User?")
overlay=overlay.sub("_Unsaved","_OwnedDraft").sub("def user: () -> ::User?","def user: () -> ::User")
common=%w[closed_validations before_auth performed_halt preview_user_id valid_fk stable_draft]
groups={"brigading"=>[%w[normal_is_new no_nil_is_new],common],"story_domain"=>[common],"story_origin"=>[common],"traffic_attribution"=>[]}
active=groups.select{|_,paths|!held.intersect?(%w[stable_reader closed_mod_note ordinary_story]) && paths.any?{|deps|!deps.intersect?(held)}}.keys
active.each do |name|
  raise unless body.sub!(/^(  def self\.tattle_on_#{name}!: .*?)_Unsaved/,'\1_OwnedDraft')
end
body+="\n#{overlay}\n" unless active.empty?
File.write("#{sig}/mod_note.rbs",body)
app=File.read("tmp/pre187app.rbs")
app.sub!(/^  def set_traffic_style: .+$/){|l|l.sub("| bool | nil","| true | nil")} unless held.include?("traffic_exits")
File.write("#{sig}/application_controller.rbs",app)
File.write("#{root}/owner187.json",JSON.pretty_generate({pins:,groups:,active:,held:,excluded:"fetch_url_attributes:231 and preview:273 before user assignment",guard:341}))
