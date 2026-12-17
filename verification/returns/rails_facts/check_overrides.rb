# frozen_string_literal: true

require "json"
raise unless Rails.env.test?
ledger = JSON.parse(File.read(ARGV.fetch(0)))
observations = []
ActiveRecord::Base.while_preventing_writes do
  ledger.fetch("rows").select { _1["rule"] }.each do |r|
    klass = r.fetch("owner").constantize
    name = r.fetch("name")
    [false,true].each do |filled|
      record = klass.new
      if filled && %w[association_read string_partition].include?(r["rule"])
        record[name] = "a/b" if r["rule"] == "string_partition"
        klass.reflect_on_all_associations(:belongs_to).each do |reflection|
          next if reflection.polymorphic?
          item = reflection.klass.new
          item[:name] = "sample" if item.has_attribute?(:name)
          record.association(reflection.name).target = item
        end
      elsif filled && r["rule"] == "tap"
        record.association(name.to_sym).target = klass.reflect_on_association(name.to_sym).klass.new
      elsif filled && r["rule"] != "string_partition"
        record[name] = "sample"
      end
      row = {owner: klass.name, name:, filled:}
      begin
        value = record.public_send(name)
        row[:observed] = value.class.name
        row[:valid] = value.nil? ? r.fetch("type").end_with?("?") : value.is_a?(r.fetch("type").delete_suffix("?").constantize)
      rescue StandardError => e
        row[:held] = e.class.name
      end
      observations << row
    end
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate(observations)) }
p observations.map { _1.fetch(:valid,:held) }.tally
raise if observations.any? { _1[:valid] == false }
