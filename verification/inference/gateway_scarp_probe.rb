# frozen_string_literal: true
# Capture only the invented fixture's call witnesses. Retain the checker's
# complete results independently of the conditional projection.
ENV["SIGFACTORY_CHECKER"] = "scarp"
ENV["SIGFACTORY_LAST_STATEMENT"] = "1"
require "test_helper"
require_relative "gateway_fixture"
require_relative "gateway_boot"
module GatewayTrace
  def results(paths = [])
    rows = super
    selected = rows.select { _1.path == "app/models/order.rb" && _1.name.start_with?("report_") }
    if selected.any?
      file = files_with_results.fetch(selected.first.path)
      calls = file.fetch("calls").select { _1.dig("start","line") >= selected.map(&:line).min }
      File.open(ENV.fetch("TRACE_FILE"),"a") { _1.puts JSON.generate(rows:selected.map(&:to_h),calls:) }
    end
    rows
  end
end
raise unless Sigfactory::ScarpProject.available?
Sigfactory::ScarpProject.prepend(GatewayTrace)
dir = ENV.fetch("PROBE_DIR")
raise unless Dir.empty?(dir)
GatewayFixture.write(dir)
status,out,err = Shop.sigfactory(dir,"rbs")
raise [status,out,err].inspect unless status.zero?
puts Digest::SHA256.file(File.join(dir,".sigfactory/facts.json")).hexdigest
puts File.readlines(File.join(dir,"sig/sigfactory/order.rbs")).grep(/def report_/)
