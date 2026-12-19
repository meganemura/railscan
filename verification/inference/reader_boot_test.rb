# frozen_string_literal: true
require_relative "reader_boot"
require "tmpdir"

source = <<~SOURCE
  def first_choice
    value = sku
    return value unless value.nil?
    second_choice
  end
  def second_choice
    value = quantity
    return value unless value.nil?
    first_choice
  end
SOURCE
facts = Rails.root.join(".sigfactory/facts.json").read
LineItem.define_attribute_methods
Dir.mktmpdir do |root|
  path = "#{root}/choices.rb"
  File.write(path,source)
  LineItem.class_eval(source,path,1)
  indexed = ReaderBoot.index(facts)
  observe = -> { ReaderBoot.observe(LineItem,path,facts,indexed:) }
  raise unless observe.call == ReaderBoot.observe(LineItem,path,facts)
  modified = JSON.parse(facts)
  model = modified["models"].find { _1["name"] == "LineItem" }
  model["attributes"].find { _1["name"] == "sku" }["reads"] = nil
  raise if ReaderBoot.observe(LineItem,path,JSON.generate(modified),indexed:)[:answers].values.any?(&:settled?)
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  100.times { observe.call }
  warn "100 passes #{Process.clock_gettime(Process::CLOCK_MONOTONIC)-started}s #{File.readlines("/proc/self/status").grep(/VmHWM/).first}"
  before = observe.call
  raise unless before[:answers].size == 2 && before[:answers].values.all? { _1.settled? && _1.values == Set["::Integer","::String"] }
  a = LineItem.new(sku:"ok",quantity:nil)
  b = LineItem.new(sku:nil,quantity:3)
  raise unless [a.first_choice,a.second_choice,b.first_choice,b.second_choice] == ["ok","ok",3,3]
  LineItem.define_method(:unrelated_probe) { 1 }
  raise unless observe.call[:answers] == before[:answers]
  LineItem.define_method(:sku) { :changed }
  raise unless a.second_choice == :changed
  changed = observe.call
  raise if changed[:answers].values.any?(&:settled?)
  LineItem.send(:remove_method,:sku)
  raise unless observe.call[:answers] == before[:answers]
  LineItem.define_method(:second_choice) { false }
  raise if observe.call[:answers].values.any?(&:settled?)
  puts JSON.generate(before.slice(:hits,:facts,:source).merge(rejected:changed[:rejected]))
end
