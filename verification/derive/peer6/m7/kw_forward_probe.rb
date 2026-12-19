require "prism"
require "digest"
require "active_support/inflector"
class Sink
  def tag = self
  def url_for(*) = "/"
  def dom_id(*) = "leaf"
  def button_to(*,**kw) = kw
  def button(**kw) = kw
  def li(**kw) = kw
  def nav(**kw) = kw
end
leaf = Struct.new(:leafable_name,:id,:book_id).new("page",1,2)
{
  "app/helpers/books_helper.rb"=>["32e1f733cf0590c4cfa54ceafd7b797e859924c51396b1949bae5c11713b150f",{book_part_create_button:[Object.new,Object]}],
  "app/helpers/leaves_helper.rb"=>["404200141c9b03a3eba821238d781894dc1aa0f810618d979cced0ea006468ec",{leaf_item_tag:[leaf],leaf_nav_tag:[leaf]}],
  "lib/rails_ext/action_text_tag_helper.rb"=>["9b839bbd4f288e7beb9232d1239cf555600a70b46f6238a6555df6f4b1d53f7b",{house_toolbar_button:["bold"]}]
}.each do |path,(sha,methods)|
  text = File.read("verification/targets/writebook/#{path}")
  raise unless Digest::SHA256.hexdigest(text) == sha
  tree = Prism.parse(text)
  raise unless tree.success?
  nodes = [tree.value]
  nodes.each { |n| nodes.concat(n.compact_child_nodes) }
  methods.each do |m,args|
    matches = nodes.grep(Prism::DefNode).select { |d| d.name == m }
    raise unless matches.one?
    Sink.class_eval(matches.first.slice,path,matches.first.location.start_line)
    sink = Sink.new
    raise unless sink.public_send(m,*args).fetch(:data).is_a?(Hash)
    [nil,false,1,Object.new,{}].each do |value|
      kw = {data:value,"data"=>:other}
      result = sink.public_send(m,*args,**kw)
      raise unless result.fetch(:data).equal?(value) && result.fetch("data") == :other
    end
    p m
  end
end
