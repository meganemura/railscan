# frozen_string_literal: true
require_relative "prior_inputs"

class Pump
  class ParcelTicket; end
  def register(cb) = @cb = cb

  def poll
    throw :cut, :limit if (@calls += 1) > 40
    @count.times { @cb.call(:foreign) } if @calls == @at
  end

  def consume(x) = @bad ||= !x.instance_of?(ParcelTicket)

  def check(at, count)
    @calls = 0
    @at = at
    @count = count
    @bad = false
    catch(:cut) { run(:other); @bad }
  end
end

rows = File.readlines(ARGV.fetch(0), chomp: true)
raise unless rows.size == 1728
counts = Hash.new(0)
rows.each_with_index do |r, i|
  next unless r == "replace"
  cb = ["a.method(:<<)", "b.method(:<<)", "->(v) { b << v }"].fetch(i%3)
  code = CASES.fetch(i/3).sub("b=[ParcelTicket.new]; ", "b=[ParcelTicket.new]; register(#{cb}); ")
                      .sub(/b = [ab]/,'poll; \0; poll')
  code = code.sub(/}; ([ab])\.each/) do
    dst = Regexp.last_match(1)
    "}; #{dst}[0,100]=[ParcelTicket.new]; #{dst}.each"
  end
  Pump.class_eval("def run(other); #{code}; end")
  raise "baseline" unless Pump.new.check(0,0) == false
  at = (1..40).find { |j| Pump.new.check(j,101) == true }
  counts[at] += 1
end
raise "missing pump" unless counts == { 1 => 319 }
warn counts.inspect
