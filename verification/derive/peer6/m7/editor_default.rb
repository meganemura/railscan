require_relative "forward_catalog"
require "active_support"
require "active_support/core_ext"
require "action_view"
file="#{ARGV.fetch(0)}/actiontext/app/helpers/action_text/tag_helper.rb"
pin(file,"e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1")
require File.expand_path(file)
class ActionText::RichText
  def self.editor = self
  def self.editor_tag(options) = options
end
class Probe
  include ActionText::TagHelper
  def main_app = self
  def rails_service_blob_url(*) = "blob"
  def rails_direct_uploads_url = "upload"
  def render(options) = options.fetch(:data)
end
%i[rich_textarea_tag rich_text_area_tag].each do |name|
  [nil,"preset",true,false].each do |default|
    data=Hash.new(default)
    result=Probe.new.public_send(name,"field",nil,{data:})
    raise unless result.equal?(data)
    raise unless data[:blob_url_template]==(default || "blob") &&
      data[:direct_upload_url]==(default || "upload")
    raise unless data.size==(default ? 0 : 2)
    p [name,default,data.size,data[:blob_url_template]]
  end
end
