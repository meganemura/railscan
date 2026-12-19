# Shop-only differential test. Hold receiver and argument fixed while
# varying creation, forwarding and invocation scopes independently.
require "json"
require File.join(File.expand_path(ARGV.fetch(0)), "permit_refinement")

module PlainSite
  def self.make(a)
    {symbol: :permit.to_proc, bound: a.method(:permit).to_proc,
     block: ->(o, k) { o.permit(k) }}
  end
  def self.fire(a) = yield(a, :x)
  def self.literal(a) = [PlainSite.fire(a, &:permit), RefinedSite.fire(a, &:permit)]
  def self.bound_fire = yield(:x)
  def self.bound_apply(cb) = [cb.call(:x), PlainSite.bound_fire(&cb), RefinedSite.bound_fire(&cb)]
  def self.apply(a, cb) = [cb.call(a, :x), PlainSite.fire(a, &cb), RefinedSite.fire(a, &cb)]
end

module RefinedSite
  using PermitRefinement::Alternate
  def self.make(a)
    {symbol: :permit.to_proc, bound: a.method(:permit).to_proc,
     block: ->(o, k) { o.permit(k) }}
  end
  def self.fire(a) = yield(a, :x)
  def self.literal(a) = [PlainSite.fire(a, &:permit), RefinedSite.fire(a, &:permit)]
  def self.bound_fire = yield(:x)
  def self.bound_apply(cb) = [cb.call(:x), PlainSite.bound_fire(&cb), RefinedSite.bound_fire(&cb)]
  def self.apply(a, cb) = [cb.call(a, :x), PlainSite.fire(a, &cb), RefinedSite.fire(a, &cb)]
end

receiver = ActionController::Parameters.new(x: 1)
sites = [PlainSite, RefinedSite]
rows = []
sites.each do |origin|
  origin.make(receiver).each do |kind, callback|
    sites.each do |caller_site|
      values = kind == :bound ? caller_site.bound_apply(callback) : caller_site.apply(receiver, callback)
      observed = values.map do |value|
        next true if value == :foreign
        raise unless value.instance_of?(ActionController::Parameters) && value[:x] == 1
        false
      end
      expected = kind == :symbol ? [caller_site == RefinedSite, false, true] : [origin == RefinedSite] * 3
      raise [origin, kind, caller_site, observed].inspect unless observed == expected
      rows << [origin.name, kind, caller_site.name, observed]
    end
  end
end
literals = sites.map do |caller_site|
  values = caller_site.literal(receiver)
  values.map do |value|
    next true if value == :foreign
    raise unless value.instance_of?(ActionController::Parameters) && value[:x] == 1
    false
  end
end
raise unless literals == [[false, true], [true, true]]
puts JSON.generate({rows:, literals:})
