require_relative "config_cycle"
sample = <<~CODE
  config.x.flags.mode = ENV["MODE"].presence
  module Helper
    DEFAULT = "fast"
    def self.included(base)
      base.setup { @saved = Rails.configuration.x.flags.values_at(:mode, :other) }
      base.teardown { set_mode(*@saved) }
    end
    def set_mode(mode = DEFAULT, other = nil)
      Rails.configuration.x.flags.mode = mode
    end
    def example
      set_mode
      set_mode nil
      ["one","two"].each { |option| set_mode option }
      {"ok"=>nil}.each { |k,v| set_mode k }
    end
  end
CODE
check = ->(s) { ConfigCycle.collect({"settings.rb"=>s},"x.flags.mode","set_mode") }
raise unless check.call(sample).dig(:result,:truthy)==[:string]
raise if check.call(sample+"set_mode 3")
raise if check.call(sample.sub('["one","two"]','[1,"two"]'))
raise if check.call(sample.sub("set_mode k","set_mode v"))
raise if check.call(sample.sub(":mode, :other",":other, :mode"))
raise if check.call(sample+"@saved = []")
raise if check.call(sample+"Rails.configuration.x.flags.mode = false")
raise if check.call(sample.sub("base.teardown","other.teardown"))
raise if check.call(sample.sub("base.setup","base.before"))
raise if check.call(sample.sub("base.teardown","base.setup"))
raise if check.call(sample.sub("base.teardown {","base.teardown { another;"))
raise unless check.call(sample)[:result][:hooks].size==2
puts "config cycle OK"
