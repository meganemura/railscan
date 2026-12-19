require "active_support"
require "active_support/core_ext"
require "json"
require "digest"
require "erb"
app,dir=ARGV
file="#{dir}/path.json"
raise unless Digest::SHA256.file(file).hexdigest=="3c1e97d52c64f7d272c7672b2b85674d40c0a555114e6db555b58739b1066fd7"
facts=JSON.load_file(file)
facts.fetch("files").each{|p,h|raise p unless Digest::SHA256.file("#{app}/#{p}").hexdigest==h}
module ActionView; end
module ActionText
  class Markdown
    UPLOADS_SIGNED_ID_EXPIRY=1
    UPLOADS_SIGNED_ID_PURPOSE="test"
    def content = "sample"
  end
end
require File.expand_path("#{app}/lib/rails_ext/action_text_has_markdown.rb")
require File.expand_path("#{app}/lib/rails_ext/action_text_tag_helper.rb")
require File.expand_path("#{app}/app/helpers/leaves_helper.rb")
class FakeRecord
  include ActionText::HasMarkdown
  def self.model_name = Struct.new(:param_key).new(name.downcase)
  def self.reflect_on_association(*) = nil
  def leaf = :leaf
  def to_signed_global_id(**) = "gid"
end
class Page < FakeRecord
  def self.reflect_on_association(key)
    Struct.new(:klass).new(ActionText::Markdown) if key=="markdown_body"
  end
  def body = ActionText::Markdown.new
end
class Picture < FakeRecord; end
class Section < FakeRecord; end
class ProbeView
  include LeavesHelper
  include ActionText::TagHelper
  attr_reader :log
  def initialize = @log=[]
  def leafable_path(*) = "url"
  def form_with(model:,**)
    log<<:yield
    builder=ActionView::Helpers::FormBuilder.allocate
    builder.instance_variable_set(:@template,self)
    builder.instance_variable_set(:@object,model)
    yield builder
  end
  def markdown_area(...)
    log<<:markdown
    super
  end
  def uploads_signed_id_for(record)
    log<<record.class.name
    super
  end
  def action_text_markdown_uploads_url(**) = "url"
  def tag = self
  def house_md(*) = log<<:done
  def play(template,page)
    template.result(binding)
  end
end
template=ERB.new(File.read("#{app}/app/views/pages/_form.html.erb").gsub("<%=","<%"))
rows=[nil,Page.new,Picture.new,Section.new].map do |obj|
  view=ProbeView.new
  failure=nil
  begin
    view.play(template,obj)
  rescue NoMethodError=>e
    raise unless e.receiver.nil?
    failure=e.name
  end
  [view.log,failure]
end
raise rows.inspect unless rows==[[[],:leaf],[[:yield,:markdown,"Page",:done],nil],
  [[:yield,:markdown],:content],[[:yield,:markdown],:content]]
view=ProbeView.new
view.markdown_area(Picture.new,:body,value:"explicit")
raise unless view.log==[:markdown,"Picture",:done]
p rows,view.log
