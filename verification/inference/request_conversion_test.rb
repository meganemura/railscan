# frozen_string_literal: true
require_relative "request_conversion"
domain = [String,NilClass,Integer,Float,TrueClass,FalseClass,Array,ActionController::Parameters,ActionDispatch::Http::UploadedFile]
src = <<~SOURCE
  def raw = params[:body]
  def converted = params[:body].to_s
  def normalized = params[:body].to_s.rstrip
  def assigned
    self.body = params[:body].to_s
  end
  def skipped = params[:body]&.to_s
  def safe_trim = params[:body]&.to_s&.strip
  def reset_nil = params[:body]&.to_s.to_s
SOURCE
klass = Class.new(ActionController::Base) { attr_accessor :body }
klass.class_eval(src)
nodes = Prism.parse(src).value.statements.body
run = ->(types) { nodes.filter_map { |n| RequestConversion.derive(klass,n,types) } }
claims = run.call(domain)
raise unless claims.map { _1[:type] } == %w[::String ::String ::String ::String? ::String? ::String] && claims.all? { _1[:raw_type].nil? }
raise unless run.call(nil).empty? && run.call(domain+[Object]).empty? && run.call(domain-[NilClass]).empty?
controller = klass.new
[{}, {body:"a "},{body:nil},{body:4},{body:1.5},{body:true},{body:false},{body:[1]},{body:{a:1}}].each do |payload|
  controller.params = ActionController::Parameters.new(payload)
  raise unless controller.skipped.nil? == controller.raw.nil? && controller.safe_trim.nil? == controller.raw.nil?
  raise unless controller.reset_nil.is_a?(String)
  raise unless [controller.converted,controller.normalized,controller.assigned].all? { String === _1 }
end
require "tempfile"
Tempfile.create do |file|
  upload = ActionDispatch::Http::UploadedFile.new(tempfile:file,filename:"probe.txt")
  controller.params = ActionController::Parameters.new(body:upload)
  raise unless controller.raw.equal?(upload) && controller.assigned.is_a?(String)
end
custom = Class.new { def to_s = 1 }
controller.params = ActionController::Parameters.new(body:custom.new)
raise unless controller.converted == 1 && run.call(domain+[custom]).empty?
klass.define_method(:params) { {} }
raise unless run.call(domain).empty?
puts claims.map { _1[:conversions] }.inspect
