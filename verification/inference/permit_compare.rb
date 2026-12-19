# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
choices = ENV["CHOICES"]
numeric = ENV["NUMERIC"]
open_page = ENV["OPEN_PAGE"]
raise if open_page && !numeric
raise if numeric && !choices
rows = ARGV.map do |path|
  before,boot,result = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  raise unless boot.fetch("boot") == result.dig("projection","proof","entry","fields","@query","boot")
  positions = [before.fetch("before"),result.fetch("mid"),result.fetch("after")].map do |snap|
    raise unless snap.fetch("failed").empty? && snap.fetch("diagnostics").empty?
    snap.fetch("calls").map { |c| [*c.values_at("path","line","name"),c["kind"]] }.sort
  end
  raise unless positions.map { |set| set.map { _1.take(3) } }.uniq.size == 1
  raise unless positions.map { |set| set.count { _1.last == "typed" } } == (open_page ? [11,21,21] : numeric ? [11,22,22] : choices ? [10,18,18] : [6,8,8])
  inputs = [before.fetch("raw"),result.fetch("candidate")]
  if choices
    raise unless inputs.last.lines.grep(/^  @(order|kind): ::Symbol\?$/).size == 2
    raise unless positions.last.reject { _1.last == "typed" }.map { _1[1,2] } == [[5,"to_sym"],[10,"to_sym"]] + (numeric ? [[14,"to_i"]] : []) + (open_page ? [[15,"=="]] : [])
    raise unless result.fetch("projection").fetch("evidence").size == (numeric && !open_page ? 4 : 3)
  end
  methods = [before.fetch("client"),result.fetch("controller_rbs")].each_with_index.map do |ctrl,i|
    lines = (ctrl+inputs[i]).lines.grep(/^  def (build|blank|filtered|initialize|payload|value|ordering|category|page):/)
    raise unless lines.size == (numeric ? 9 : choices ? 8 : 6)
    lines.map { |l| l.chomp }.sort
  end
  raise unless methods.map { |ms| ms.count { _1.end_with?(" -> untyped") } } == (open_page ? [6,1] : numeric ? [6,0] : choices ? [5,0] : [3,0])
  raise unless inputs.first.include?("untyped input") && inputs.last.include?("::Integer]) input") &&
    inputs.last.include?("@query: ::ActionController::scalar_parameter?")
  if open_page
    raise if inputs.last.include?("@page:")
    raise unless inputs.last.include?("page: untyped }") && methods.last.grep(/def page: .* -> untyped$/).one?
    raise unless result.dig("projection","evidence").map { _1["key"] }.sort == %w[kind order q]
  end
  puts methods.last
  p positions.first - positions.last
  [positions,methods,inputs]
end
raise unless rows.uniq.one?
