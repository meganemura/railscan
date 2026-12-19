# frozen_string_literal: true
require_relative "request_sites"
class RequestProbeController < ActionController::Base
end
src = <<~SOURCE
  class RequestProbeController
    def edit(draft)
      @draft = draft
      @draft.body = params[:body].to_s
      text = params[:body]&.to_s
      draft.body = text
      text = params[:body].to_s
      text = params[:body]
      draft.body = text
      text = params[:body].to_s
      text = params[:body] if params[:reset]
      draft.body = text
      draft.body = params[:body]
      :done
    end
  end
SOURCE
eval(src)
class DraftProbe
  attr_accessor :html
  def rendered = "html"
  def []=(key,value)
    @body = value
  end
end
writer = 'def body=(value); self[:body] = value.to_s.rstrip; self.html = rendered; end'
DraftProbe.class_eval(writer)
target = "::DraftProbe#body="
writers = {target=>Prism.parse(writer).value.statements.body.first}
core = File.read(Gem.loaded_specs.fetch("rbs").full_gem_path+"/core/builtin.rbs")
path = "app/controllers/request_probe_controller.rb"
rows = Prism.parse(src).value.statements.body.first.body.body.first.body.body.grep(Prism::CallNode).map do |stmt|
  loc = stmt.location
  a = {"line"=>loc.start_line,"column"=>loc.start_column}
  b = {"line"=>loc.end_line,"column"=>loc.end_column}
  {"site"=>[path,Digest::SHA256.hexdigest(src),a,b,stmt.name.to_s],"hold"=>[],"candidates"=>[target],"dependencies"=>["body:#{target}"]}
end
run = ->(edges,source=src,boot="test",domain=[String,NilClass,Integer]) do
  RequestSites.derive(RequestProbeController,source,path,domain,boot,{"boot"=>"test","rows"=>edges},writers,core)
end
claims = run.call(rows)
raise unless rows.size == 5 && claims.map { _1[:argument] } == %w[::String ::String?]
raise unless run.call(rows+rows).empty? && run.call(rows,src+" ").empty? && run.call(rows,src,"stale").empty?
raise unless run.call(rows,src,"test",nil).empty? && run.call(rows.map { _1.merge("hold"=>["unknown"]) }).empty?
controller = RequestProbeController.new
[nil,1,"a "].each do |value|
  controller.params = ActionController::Parameters.new(body:value)
  draft = DraftProbe.new
  writes = []
  draft.define_singleton_method(:body=) { |x| writes << x; super(x) }
  raise unless controller.edit(draft) == :done && writes == [value.to_s,value&.to_s,value,value.to_s,value]
end
puts claims.map { [_1[:edge]["site"][2],_1[:argument]] }.inspect

branch = <<~CODE
  if params[:reset]
    text = params[:other].to_s
  else
    text = params[:body]&.to_s
  end
CODE
template = src.sub("text = params[:body]&.to_s",branch)
variants = [template,template.sub("text = params[:other].to_s","return :early"),
  template.sub("text = params[:other].to_s","text = params[:other]"),
  template.sub("text = params[:other].to_s","other = params[:other].to_s")]
variants.each_with_index do |source,i|
  edges = rows.map.with_index do |row,j|
    file,_,a,b,name = row["site"]
    shift = j.zero? ? 0 : branch.count("\n")
    row.merge("site"=>[file,Digest::SHA256.hexdigest(source),a.merge("line"=>a["line"]+shift),b.merge("line"=>b["line"]+shift),name])
  end
  result = run.call(edges,source)
  raise unless result.size == (i < 2 ? 2 : 1)
  next if i >= 2
  raise unless result.last[:argument] == "::String?" && result.last[:seed][:arms].size == 2-i
  eval(source)
  [true,false].each do |reset|
    controller.params = ActionController::Parameters.new(body:nil,other:1,reset:reset)
    draft = DraftProbe.new
    writes = []
    draft.define_singleton_method(:body=) { |x| writes << x; super(x) }
    exit_value = controller.edit(draft)
    if i == 1 && reset
      raise unless exit_value == :early && writes == [""]
    else
      raise unless exit_value == :done && writes.size == 5 && writes[1] == (reset ? "1" : nil)
    end
  end
end
puts "branch, early exit, raw and mismatched local checked"
