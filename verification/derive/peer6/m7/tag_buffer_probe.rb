require "active_support"
require "active_support/core_ext"
require "erb"
require "digest"
require "json"
app,rails,out = ARGV
$LOAD_PATH.unshift(File.expand_path("#{rails}/actionview/lib"))
require "action_view/helpers/tag_helper"
file = ActionView::Helpers::TagHelper::TagBuilder.instance_method(:content_tag_string).source_location.first
raise unless Digest::SHA256.file(file).hexdigest == "55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb"
%w[app/helpers/leaves_helper.rb app/helpers/invitations_helper.rb lib/rails_ext/action_text_tag_helper.rb].each do |p|
  require File.expand_path("#{app}/#{p}")
end
class BufferHost
  include ActionView::Helpers::TagHelper, InvitationsHelper, LeavesHelper, ActionText::TagHelper
  def dom_id(*) = "item"
  def file_field_tag(*) = "file"
  def uploads_signed_id_for(*) = "signed"
  def action_text_markdown_uploads_url(*) = "url"
  def capture(*args,&block) = block&.call(*args)
  def safe_join(parts,*) = parts.join.html_safe
end
class BufferPage
  def self.model_name = Struct.new(:param_key).new("page")
end
h = BufferHost.new
leaf = Struct.new(:id,:book_id,:leafable_name).new(1,2,"page")
calls = {leaf_item_tag:[leaf],leaf_nav_tag:[leaf],house_toolbar:[],house_toolbar_button:["bold"],
 house_toolbar_file_upload_button:[],button_to_copy_to_clipboard:["url"],web_share_button:["url","title","text"],
 markdown_area:[BufferPage.new,:body]}
raise unless calls.keys.map(&:to_s).sort == JSON.load_file("#{out}/sources.json").keys.sort
calls.each do |name,args|
  kw = name == :markdown_area ? {value:"body"} : {}
  raise name.inspect unless h.public_send(name,*args,**kw).is_a?(ActiveSupport::SafeBuffer)
  value = h.public_send(name,*args,**kw) { "content" }
  raise name.inspect unless value.is_a?(ActiveSupport::SafeBuffer)
end
calls.each do |name,args|
  next if name == :markdown_area
  raise unless h.public_send(name,*args) { break 42 } == 42
end
samples = [{id:"a","id"=>"b"},{data:{a_b:"a","a-b"=>"b"}},{data:{x:"a"},"data-x"=>"b"},
  {title:nil,"title"=>"b"},{id:"a",title:"b"}]
rows = samples.map do |opts|
  v = h.tag.button(**opts)
  raise unless v.is_a?(ActiveSupport::SafeBuffer)
  fields = v.scan(/ ([a-z-]+)="([ab])"/)
  raise unless v == "<button"+fields.map { |k,s| %Q{ #{k}="#{s}"} }.join+"></button>"
  fields
end
p rows
File.write("#{out}/attrs.json",JSON.generate(rows))
