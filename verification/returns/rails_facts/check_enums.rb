# frozen_string_literal: true

require "json"
raise unless Rails.env.test?
rows = JSON.parse(File.read(ARGV.fetch(0)))
results = []
ActiveRecord::Base.while_preventing_writes do
  rows.select { _1["type"] }.each do |r|
    klass = r.fetch("owner").constantize
    key, method = r.values_at("key","method")
    next if method.end_with?("!")
    if method.start_with?("self.")
      relation = klass.public_send(method.delete_prefix("self."))
      results << [klass.name,method,relation.is_a?(ActiveRecord::Relation) && relation.klass == klass]
    else
      (r.fetch("labels") + [nil]).each do |label|
        record = klass.new(key => label)
        results << [klass.name,method,label,record.public_send(key) == label &&
          record.public_send(method) == (label == r.fetch("label"))]
      end
    end
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate(results)) }
p results.map(&:last).tally
raise unless results.all?(&:last)
