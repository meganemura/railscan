require "action_controller"
require "json"
require "digest"
class RenderDemoController < ActionController::Base; end
class RenderInput
  def initialize(value) = @value = value
  def render_in(view) = @value
end
class PartialRenderer
  def initialize(value) = @value = value
  def render_partial(view,options) = @value
end
view_class = RenderDemoController.view_context_class
view = view_class.new(ActionView::LookupContext.new([]),{},RenderDemoController.new)
view.singleton_class
entry = view.method(:render)
raise unless entry.owner==ActionView::Helpers::RenderingHelper
p Digest::SHA256.file(entry.source_location.first).hexdigest
[["ok",String],[["bad"],Array]].each do |value,kind|
  renderer = PartialRenderer.new(value)
  view.define_singleton_method(:view_renderer){renderer}
  raise unless view.method(:render)==entry &&
    view.render(RenderInput.new(value)).class==kind &&
    view.render("books/edit_mode",checked:true).class==kind
end

require_relative "forward_catalog"
input,inventory,compact,final,out = ARGV
raw = pin(input,"d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685")
pin(inventory,"480c157ab6a65a830b2c481b6ca7207baedef1bb595b7d68d6be7872a2b20a48")
Dir.mkdir(out)
# host_emit uses local and shadow as names for two independent inputs.
profiles = {"local"=>%w[rich_text_area_tag rich_textarea_tag],"shadow"=>%w[editing_mode_toggle_switch]}
profiles.each do |stage,names|
  cert = JSON.parse(raw)
  dropped = []
  cert["methods"].each_with_index do |m,i|
    next unless names.include?(m["source"]["name"])
    table = m["rule"]["linear"]["body"]["table"]
    raise unless table.map{|row|row["key"]}==["render"]
    table.clear
    dropped << i
  end
  raise unless dropped.size==names.size
  keys = cert["rows"].filter_map do |r|
    q = r["proj"]["query"]
    JSON.parse(r["proj"]["candidate"]["key"]).take(2) if q && !dropped.include?(q["methodId"])
  end
  File.write("#{out}/#{stage}.keys",JSON.generate(keys))
  File.write("#{out}/#{stage}.stale",JSON.generate(cert))
end
abort unless system(RbConfig.ruby,"#{__dir__}/host_emit.rb",compact,final,out)
profiles.each_key do |stage|
  cert = JSON.load_file("#{out}/#{stage}.stale")
  cert["decoded"] = JSON.load_file("#{out}/#{stage}/audit/all.json").last
  File.write("#{out}/#{stage}.current",JSON.generate(cert))
  %w[stale current].each do |state|
    log,ok = Open3.capture2e("lean","--run","#{__dir__}/ScopeRead.lean","#{out}/#{stage}.#{state}",inventory)
    raise log[0,300] unless ok.success? && JSON.parse(log.lines.last)==(state=="current")
    p [stage,state,log.lines.last]
  end
end
