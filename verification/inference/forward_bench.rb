# frozen_string_literal: true
require 'set'
require 'sigfactory/results'
R = Sigfactory::Results

def item(owner,name,family=[])
  R::Method.new(owner:, name:, family:, singleton:false, overloaded:false, declared:false, library:nil)
end

def pattern(n,invalid)
  methods = []
  made = []
  links = {}
  written = {["::Host","self_view"] => "::Host",["::Host","seed"] => "::String"}
  n.times do |i|
    name = "f#{i}"
    methods << item("::Host",name,invalid && i.zero? ? ["::Missing"] : [])
    methods << item("::Host::HelperMethods",name)
    links[["::Host::HelperMethods",name]] = ["::Host",name]
    target = i == 0 ? "seed" : "f#{i-1}"
    made << R::Delegation.new(owner: "::Host",name:,method:target,to:"self_view",allow_nil:false)
  end
  [methods.reverse,links,made,written]
end

[8,32,96,192].each do |n|
  [false,true].each do |invalid|
    methods,forwards,delegations,written = pattern(n,invalid)
    t=Process.clock_gettime(Process::CLOCK_MONOTONIC)
    alloc=GC.stat(:total_allocated_objects)
    result=R.decide(methods,[],forwards:,delegations:,written:)
    elapsed=Process.clock_gettime(Process::CLOCK_MONOTONIC)-t
    p [n,invalid,result.count(&:type),result.count(&:pure),elapsed.round(6),GC.stat(:total_allocated_objects)-alloc,File.read('/proc/self/status')[/^VmHWM:.*$/]]
    if ARGV.include?("native")
      raise unless result.all? { |r| invalid ? (!r.type && !r.pure && r.reason) : r.type == "::String" }
    end
  end
end
