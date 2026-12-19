# frozen_string_literal: true
require "json"
require_relative "write_recovery"
class Rebinding
  def initialize(shared)
    @shared = shared
  end
  def perturb
    @shared << 17
  end
  def restore(x)
    perturb
    @value = x
    0
  end
  attr_reader :value
end
xs = ["a"]
r = Rebinding.new(xs)
r.restore(xs)
raise unless r.value.equal?(xs) && !r.value.all? { String === _1 }
ARGV.each do |file|
  a,b = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  src = a["source"]
  rows = b["mid"]["calls"].map { _1.transform_keys(&:to_sym) }
  run = ->(s,edges=rows) { WriteRecovery.derive(s,"Coupon",edges,a["boot"]) }
  heap = run.call(src).fetch(:recover).fetch(:heap)
  raise unless heap[:status] == :required && heap[:evidence].first[:effect] == :literal_stores_only
  raise unless run.call(src.sub("@buffer = false","@other << 17")).empty?
  raise unless run.call(src,rows.reject { _1[:name] == "perturb" }).empty?
end
