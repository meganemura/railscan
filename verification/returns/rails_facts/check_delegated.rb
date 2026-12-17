# frozen_string_literal: true

require "json"
raise unless Rails.env.test?
rows = JSON.parse(File.read(ARGV.fetch(0))).select { _1["type"] }
results = []
ActiveRecord::Base.while_preventing_writes do
  rows.each do |r|
    klass = r["owner"].constantize
    name = r["name"]
    if name.start_with?("self.")
      value = klass.public_send(name.delete_prefix("self."))
      ok = if r["type"] == "::Array[::String]"
             value == r["types"]
           else
             ActiveRecord::Relation === value && value.klass == klass
           end
      results << [klass.name,name,ok]
      next
    end
    r["types"].each do |target|
      obj = klass.new(r["role"]=>target.constantize.new)
      value = obj.public_send(name)
      expected = r["type"]
      ok = if expected == "bool"
             [true,false].include?(value)
           elsif value.nil?
             expected.end_with?("?")
           else
             value.is_a?(expected.delete_suffix("?").constantize)
           end
      results << [klass.name,name,target,ok]
    end
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate(results)) }
p results.map(&:last).tally
raise unless results.any? && results.all?(&:last)
