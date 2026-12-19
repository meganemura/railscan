# frozen_string_literal: true
require "action_view"
require "active_support/core_ext"
require "tmpdir"
require "json"

class Once
  include Enumerable
  class Repeated < StandardError; end

  def initialize(rows)
    @rows = rows
  end

  def decorate(row)
    return nil if row.nil?
    row
  end

  def each
    raise Repeated if @used
    @used = true
    @rows.each { |row| yield decorate(row) }
  end
end

Item = Data.define(:id)
Reply = Data.define(:name)
Dir.mktmpdir do |dir|
  File.write(File.join(dir,"_item.html.erb"),'<%= item.class.name %>:<%= item.id %>')
  File.write(File.join(dir,"_reply.html.erb"),'<%= reply.class.name %>:<%= reply.name %>')
  File.write(File.join(dir,"_mutate.html.erb"),'<% @rows.clear %>')
  template = <<~ERB
    <% if @mode == :items %>
      <%= render partial: "item", collection: @rows, as: :item %>
    <% elsif @mode == :replies %>
      <% @rows.each do |row| %>
        <%= render partial: "reply", locals: {reply: row} %>
      <% end %>
    <% end %>
  ERB
  view = ActionView::Base.with_empty_template_cache.with_view_paths([dir])
  render = lambda do |mode,rows|
    view.assign("mode"=>mode,"rows"=>rows)
    view.render(inline:template).strip
  end
  empty = [].freeze
  raise unless render.call(:items,empty).empty? && render.call(:replies,empty).empty?
  records = [Item.new(3)].freeze
  raise unless render.call(:items,records) == "Item:3"
  once = Once.new([Reply.new("ok")])
  raise unless render.call(:replies,once) == "Reply:ok"
  begin
    render.call(:replies,once)
    raise "missing repeat error"
  rescue ActionView::Template::Error => e
    raise unless Once::Repeated === e.cause
  end
  exposed = [Item.new(9)]
  view.assign("rows"=>exposed)
  view.render(partial:"mutate",collection:exposed,as: :item)
  raise unless exposed.empty?
  puts JSON.generate(action_view:ActionView.version.to_s,empty_yields:0,collection:"Item",each:"Reply",
    repeated:"Once::Repeated",partial_mutated_collection:true)
end
