# frozen_string_literal: true

# Only call generated readers on fresh, unsaved test records.
require "json"
require_relative "json_values"
def json_value?(value)
  case value
  when Hash then value.all? { |k,v| k.is_a?(String) && json_value?(v) }
  when Array then value.all? { json_value?(_1) }
  when String, Integer, Float, NilClass, TrueClass, FalseClass then true
  else false
  end
end
raise "requires disposable test environment" unless Rails.env.test?
ledger = JSON.parse(File.read(ARGV.fetch(0)))
raise unless ledger["mode"] == "boot"
rows = ledger["rows"].select do |r|
  %w[column attribute].include?(r["kind"]) && r["type"] && r["observed"] &&
    (r["observed"]["attribute"] || r["observed"]["owner"] == "ActiveRecord::AttributeMethods::PrimaryKey")
end
results = []
ActiveRecord::Base.while_preventing_writes do
  rows.each do |r|
    klass = r["owner"].constantize
    field = r["name"]
    [false,true].each do |explicit|
      entry = {owner: klass.name, field:, expected: r["type"], explicit:}
      begin
        record = explicit ? klass.new(field => nil) : klass.new
        value = record.public_send(field)
        type = entry[:expected].delete_suffix("?")
        entry[:observed] = value.class.name
        entry[:valid] = if value.nil?
                          entry[:expected].end_with?("?")
                        elsif type.start_with?("(")
                          type.scan(/"([a-z_]\w*)"/).flatten.include?(value)
                        elsif type == RailsFacts::JsonValues::NAME
                          json_value?(value)
                        elsif type == "bool"
                          [true,false].include?(value)
                        elsif type.start_with?("::Array[")
                          element = type.delete_prefix("::Array[").delete_suffix("]").delete_suffix("?")
                          value.is_a?(Array) && value.all? { |v| v.nil? || v.is_a?(element.constantize) }
                        else
                          value.is_a?(type.constantize)
                        end
      rescue StandardError => e
        entry[:held] = e.class.name
      end
      results << entry
    end
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate(results)) }
p results.map { _1.fetch(:valid,:held) }.tally
p results.select { _1[:valid] == false }.take(5)
raise if results.empty? || results.any? { _1[:valid] == false }
