require "active_support"
require "active_support/core_ext"
require "erb"
require "prism"
require "json"
require "digest"
app,rails,dir=ARGV
File.readlines("#{__dir__}/view_yield.rb").drop_while{|x|x.chomp!="__END__"}.drop(1).each do |line|
  h,p=line.split
  raise p unless Digest::SHA256.file("#{p.start_with?("actionview/") ? rails : app}/#{p}").hexdigest==h
end
file="#{dir}/links.json"
raise unless Digest::SHA256.file(file).hexdigest=="2da297d162d4cd79b76d50da61780cda58c76fbbeee8e761f1c8301b36524068"
$LOAD_PATH.unshift(File.expand_path("#{rails}/actionview/lib"))
require "action_view/helpers/tag_helper"
module ActionView
  class OutputBuffer
    def capture = yield
  end
  class Helpers::FormBuilder
    def initialize(*) = nil
  end
end
%w[books leaves invitations arrangement].each{|x|require File.expand_path("#{app}/app/helpers/#{x}_helper.rb")}
require File.expand_path("#{app}/lib/rails_ext/action_text_tag_helper.rb")
class YieldProbe
  include ActionView::Helpers::TagHelper
  include BooksHelper, LeavesHelper, InvitationsHelper, ArrangementHelper, ActionText::TagHelper
  def dom_id(*) = "id"
  def arrangement_actions = "act"
  def book_leaves_moves_url(*) = "path"
  def leafable_path(*) = "leaf"
  def file_field_tag(*) = "file"
  def url_for(*) = "path"
  def method_for_options(*) = :post
  def convert_options_to_data_attributes(_,x) = x
  def form_with_generates_ids = true
  def _object_for_form_builder(x) = x
  def convert_to_model(x) = x
  def model_name_from_record_or_class(*) = Struct.new(:param_key).new("page")
  def default_form_builder_class = ActionView::Helpers::FormBuilder
end
%w[navigation form].each do |file_name|
  src="#{rails}/actionview/lib/action_view/helpers/#{file_name}_helper.rb"
  nodes=[Prism.parse_file(src).value]
  nodes.each{|x|nodes.concat(x.compact_child_nodes)}
  nodes.grep(Prism::DefNode).each do |n|
    next unless %i[button_to form_with instantiate_builder].include?(n.name)
    YieldProbe.class_eval(n.slice,src,n.location.start_line)
  end
end
obj=Struct.new(:leaf,:id,:book_id,:leafable_name).new(:leaf,1,2,"page")
inputs={house_toolbar:[],house_toolbar_button:["x"],house_toolbar_file_upload_button:[],
  leaf_item_tag:[obj],leaf_nav_tag:[obj],leafable_edit_form:[obj],arrangement_tag:[obj],
  book_part_create_button:[obj,Object],book_toc_tag:[obj],button_to_copy_to_clipboard:["url"],
  web_share_button:["url","title","text"]}
links=JSON.load_file(file)
inputs.each do |method,args|
  options=method==:leafable_edit_form ? {id:"leafable-editor"} : {}
  actual=catch(:at_yield) do
    YieldProbe.new.public_send(method,*args,**options){|*values|throw :at_yield,values.map{|v|"::"+v.class.name}}
    raise "no yield"
  end
  matches=links.select{|key,_|key.last==method.to_s}.map{|_,r|r["arguments"]}.uniq
  raise [method,actual,matches].inspect unless matches==[actual]
end
puts "#{inputs.size} observed argument vectors agree"
other=Class.new{def initialize(*) = nil}
custom=catch(:custom) do
  YieldProbe.new.leafable_edit_form(obj,builder:other){|b|throw :custom,b.class}
end
raise unless custom==other
# A zero-argument lambda can fail even if a loose Ruby block accepts it.
begin
  YieldProbe.new.house_toolbar(&->{"value"})
  raise "missing arity failure"
rescue ArgumentError => e
  raise unless e.message.include?("given 1, expected 0")
end
