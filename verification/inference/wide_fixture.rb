# frozen_string_literal: true
root = ARGV.fetch(0)
fields = Array.new(32) { |i| "field_#{i}" }
File.write("#{root}/app/models/wide_value.rb","WideValue = Data.define(#{fields.map { ":#{_1}" }.join(', ')})\n")
args = fields.each_index.map { |i| i == 2 ? "external" : i.to_s }.join(", ")
File.write("#{root}/app/services/wide_export.rb",<<~SRC)
  class WideExport
    def keep(external) = WideValue.new(#{args}).with(field_1: "a").field_31
    def replace(external) = WideValue.new(#{args}).with(field_2: Money.new(42)).field_2.cents
    def twice(external) = WideValue.new(#{args}).with(field_1: 2).with(field_1: "abc").field_1.upcase
    def independent(external) = WideValue.new(#{args}).with(field_1: "a", field_31: Money.new(1)).field_1
    def unknown(external) = WideValue.new(#{args}).with(field_1: 1).field_2
    def dynamic(external, updates) = WideValue.new(#{args}).with(**updates).field_1
  end
SRC
