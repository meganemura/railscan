# frozen_string_literal: true
require_relative "rest_flags"
source = <<~CODE
  module Config
    FLAGS = { a: true, b: false }
  end
  class Engine < Base
    def initialize(*options)
      super
    end
  end
  Engine.new(Config::FLAGS)
CODE
check = ->(s) { RestFlags.infer({"a.rb"=>s},"Engine","Config::FLAGS") }
raise unless check.call(source).first == "options"
["Engine.new(external)", "Engine.new(*Config::FLAGS)", "Config::FLAGS[:b] = nil",
 "Config::FLAGS = {}", "Config::FLAGS.update(a: nil)", "Engine.new(Config::FLAGS, 2)"].each do |expr|
  raise expr if check.call(source+expr)
end
raise if check.call(source.sub("true","unknown"))
raise if check.call(source.sub("super","super()"))
raise if check.call(source.sub("*options","x,*options"))
