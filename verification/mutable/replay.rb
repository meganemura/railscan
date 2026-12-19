# frozen_string_literal: true

require "digest"
require "json"

expected = "8802515bf48f24ccdd671b6bf4077af04c1e5690bb6e7d382b5a7850848c6e27"
raise "unknown template inventory" unless Digest::SHA256.file(File.join(__dir__, "inputs.rb")).hexdigest == expected
require_relative "inputs"

# Independent finite template semantics. a and b are registers false
# and true. Dead result locals and aliases used exactly once are inlined.
# For conditional alternatives include both normal entry paths. A failed
# send on an unassigned b cannot reach the final each.
def paths(group, index)
  copy = ".copy true false"
  push = ".edit false (.push .outside)"
  via = ".edit true (.push .outside)"
  fresh = ".alloc true [.fresh true]"
  if group == :classes
    form, value = index.divmod(5)
    x = ["(.fresh true)", "(.fresh false)", ".outside", ".null", ".falsity"].fetch(value)
    ops = [[".edit false (.push #{x})"],
           [".edit true (.push #{x})"],
           [".ifLength false 1 true (.push #{x})"],
           [".edit true (.push #{x})", ".edit true (.pop 0)"],
           [".edit false (.push #{x})", ".edit false (.pop 1)"],
           [".edit true (.push #{x})", ".edit false (.push (.fresh true))", ".edit false (.pop 1)"]]
    return [[copy, *ops.fetch(form)]]
  end
  case index / 2
  when 0..4 then [[push]]
  when 5 then [[copy, via, ".copy false true"]]
  when 6 then [[], [push]]
  when 7 then [[], [".edit false (.splice 0 1 [.outside])"]]
  when 8 then [[".alloc false [.fresh true, .outside]"]]
  when 9, 10 then [[copy, via]]
  when 11 then [[fresh, via], [fresh, copy, via]]
  when 12 then [[fresh, via], [fresh, ".copy false true", via]]
  when 13 then [[fresh, via], [fresh, ".swap", via]]
  when 14 then [[".barrier", push]] # singleton pop, no standard rule
  when 15 then [[copy]] # reverse of a singleton
  when 16..20 then [[]]
  else raise "unknown binding"
  end
end

def lean_paths(paths)
  "[" + paths.map { "[#{_1.join(', ')}]" }.join(", ") + "]"
end

# The input is a proposed argument decision, never executable source.
# Only these fixed synthetic controls are executed.
reports = JSON.parse(File.binread(ARGV.fetch(0)), allow_duplicate_key: false)
raise "incomplete report" unless reports.is_a?(Array) && reports.size == 72
scope = Module.new
scope.module_eval("class Token; end; class Ticket; end; class Foreign; end; class Relay; end")
counts = Hash.new(0)
puts "import Mutation", "open Mutable Observer"
Inputs.each do |group, index, expected, code|
  src = "def run(other); #{code}; end"
  row = reports.shift
  key = [group.to_s, index, Digest::SHA256.hexdigest(src), expected]
  raise "wrong subject" unless row.size == 6 && row.first(4) == key
  initial, result = row.last(2)
  allowed = ["::#{expected}", "untyped"]
  raise "invalid decision" unless allowed.include?(initial) && allowed.include?(result)
  raise "promotion" if initial == "untyped" && result != initial
  klass = scope.const_get(:Relay, false)
  scope.module_eval("class Relay; #{src}; end")
  relay = klass.new
  seen = []
  relay.define_singleton_method(:consume) { |x| seen << x }
  relay.run(:outside)
  raise "no witness" if seen.empty?
  tag = seen.map do |x|
    if x.instance_of?(scope.const_get(expected, false)) then ".token"
    elsif x.nil? then ".nilValue"
    elsif x.equal?(false) then ".falseValue"
    else ".external"
    end
  end
  id = "#{group}_#{index}"
  ps = paths(group, index)
  puts "def paths_#{id} : List (List Op) := #{lean_paths(ps)}"
  puts "theorem checked_#{id} : verifies paths_#{id} #{result != 'untyped'} = true := by decide +kernel"
  puts "example : verifies paths_#{id} #{result == 'untyped'} = false := by decide +kernel"
  puts "example : check paths_#{id} paths_#{id}.tail true = false := by decide +kernel"
  # The truthy control takes the last path. Barriers have no post-state claim.
  unless ps.last.include?(".barrier")
    puts "example : final [#{ps.last.join(', ')}] = [#{tag.join(', ')}] := by decide +kernel"
  end
  observed = tag.all? { _1 == ".token" }
  counts[[group, observed, result != "untyped"]] += 1
end
warn counts.inspect
