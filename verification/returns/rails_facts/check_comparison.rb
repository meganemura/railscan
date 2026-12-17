# frozen_string_literal: true

require "json"
require_relative "diagnostic_delta"

root = ARGV.fetch(0)
%w[scarp steep].each do |checker|
  old,now = %w[base revised].map { JSON.parse(File.read("#{root}/#{checker}-#{_1}.json")) }
  result = RailsFacts::DiagnosticDelta.compare(old,now)
  raise "diagnostic changes: #{checker}" unless old.fetch("diagnostics") == now.fetch("diagnostics")
  %i[positions lost_declaration changed_concrete].each do |kind|
    raise "#{checker}: #{kind}" unless result[:changes].fetch(kind,[]).empty?
  end
  result[:changes].fetch(:other,[]).each do |_,before,after|
    raise "unclassified change" unless before&.include?("untyped") && after && !after.include?("untyped")
  end
  p [checker,result[:counts]]
end
