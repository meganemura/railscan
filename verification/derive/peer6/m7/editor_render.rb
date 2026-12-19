require_relative "forward_catalog"
require "active_support"
require "active_support/core_ext"
require "action_view"
rails,source,out=ARGV
file="#{rails}/actiontext/app/helpers/action_text/tag_helper.rb"
pin(file,"e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1")
lib="#{source}/actiontext/lib/action_text"
pin("#{lib}/editor.rb","0385967db87945e38983cdb9dbb26dde50fbb21b21ee74f9bb1361417c12b853")
pin("#{lib}/editor/trix_editor.rb","e477862aad1284706a9beb18fe02810fc0358e7c85c1ecf05cee9d0da019a74e")
require File.expand_path("#{lib}/editor.rb")
require File.expand_path("#{lib}/editor/trix_editor.rb")
require File.expand_path(file)
class ActionText::RichText
  def self.editor = ActionText::Editor::TrixEditor.new
end
class EditorView
  include ActionText::TagHelper
  attr_reader :events
  def initialize(upload)
    @events=[]
    @app=Object.new
    @app.define_singleton_method(:rails_direct_uploads_url){"upload"} if upload
    @app.define_singleton_method(:rails_service_blob_url){|*| "blob"}
  end
  def main_app = @app
  def capture
    events<<:capture
    yield
  end
  def render(tag) = tag.render_in(self)
  def hidden_field_tag(name,value,**)
    events<<[:hidden,name,value]
    "input"
  end
  def content_tag(name,_,options)
    events<<[:content,name,options.fetch(:class)]
    "editor"
  end
end
cases=[]
%i[rich_textarea_tag rich_text_area_tag].product([nil,"","text"],[true,false],[true,false],[true,false],[true,false]).each do |name,value,override,block,upload,preset|
  view=EditorView.new(upload)
  data=preset ? {blob_url_template:"old"} : {}
  opts={data:data}
  opts[:value]="override" if override
  original=opts.dup
  expected=override ? "override" : value
  capture=block && expected.nil?
  fn=block ? proc{"captured"} : nil
  result=view.public_send(name,"content",value,opts,&fn)
  raise unless opts==original && opts.fetch(:data).equal?(data) && result=="inputeditor"
  raise unless data=={blob_url_template:preset ? "old" : "blob"}.merge(upload ? {direct_upload_url:"upload"} : {})
  raise unless view.events==(capture ? [:capture] : [])+
    [[:hidden,"content",capture ? "captured" : expected],[:content,"trix-editor","trix-content"]]
  cases<<[name,value,override,block,upload,preset,view.events,data]
end
Dir.mkdir(out)
%w[EditorOptions EditorRender].each{|f|FileUtils.cp("#{__dir__}/#{f}.lean",out)}
Dir.chdir(out) do
  abort unless system("lean","-o","EditorOptions.olean","EditorOptions.lean")
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","EditorRender.lean")
  File.write("events.json",JSON.generate(cases))
end
p [ActiveSupport::VERSION::STRING,cases.size,cases.count{|c|c[6].include?(:capture)}]
