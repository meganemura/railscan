# frozen_string_literal: true
require "json"
reports = (0..2).map { JSON.parse(File.read("#{ARGV.first}/#{_1}/report.json")) }
provisional = reports.map { |r| r["evidence"].select { _1["provisional"] } }
raise unless provisional.map(&:size) == [2,0,0]
raise unless provisional.first.map { _1.dig("association","model") }.sort == %w[LineItem Order]
raise unless reports.last["state"] == reports.last["updated"]
raise if reports.last["evidence"].to_json.include?('"provisional":true')
