# frozen_string_literal: true

require "sigfactory"
require_relative "yield_origin"

def classify(code)
  tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("demo.rb", 1, source: code))
  YieldOrigin.inspect_method(tree, constructor: :Ticket, observer: :consume)
end

class Ticket; end
class Relay
  attr_reader :items
  def initialize = @items = []
  def consume(x) = @items << x
end

counts = Hash.new(0)
assign = ["", "b = a", "a = b", "a = [Ticket.new]", "b = [Ticket.new]"]
edits = ["", "a << other", "b << other", "b << Ticket.new"]
assign.product(edits, assign, %w[a b], ["", "a", "b"]).each do |first, edit, second, from, during|
  tail = during.empty? ? "" : "; #{during} << other if #{during}.length == 1"
  code = "def run(other); a = [Ticket.new]; b = [Ticket.new]; #{first}; #{edit}; #{second}; " \
         "#{from}.each { |x| consume(x)#{tail} }; end"
  Relay.class_eval(code)
  instance = Relay.new
  instance.run(:outside)
  state = classify(code)
  observed = instance.items.include?(:outside) ? :tainted : :local
  raise [code, state, observed].inspect unless state == observed
  counts[state] += 1
end
["a.reverse!", "send(:consume, x)", "a = [other]", "b << other if external", "a << x"].each do |statement|
  code = "def run(other); a = [Ticket.new]; a.each { |x| consume(x); #{statement} }; end"
  raise code unless classify(code) == :open
end
p counts
