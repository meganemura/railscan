# frozen_string_literal: true

require "json"
raise unless Rails.env.test?
input, output = ARGV
rows = JSON.parse(File.read(input)).select { _1["type"] }
observations = []
rows.group_by { |r| [r["owner"],r["column"],r["key"]] }.each do |(owner,column,key), entries|
  read = entries.find { _1["role"] == "read" } or next
  sample = {"::String?" => "example", "::Integer?" => 7, "bool?" => true}.fetch(read["type"])
  record = owner.constantize.new
  [nil,sample,:apply,nil,:apply].each_with_index do |value,index|
    if value == :apply
      record.changes_applied
    elsif !index.zero?
      record.public_send("#{read['name']}=",value)
    end
    entries.each do |row|
      if row["role"] == "restore"
        copy = owner.constantize.new
        copy.public_send("#{read['name']}=",sample) if index >= 1
        copy.changes_applied if index >= 2
        copy.public_send("#{read['name']}=",nil) if index >= 3
        copy.changes_applied if index >= 4
        previous = copy.public_send("#{read['name']}_was")
        result = copy.public_send(row.fetch("name"))
        raise unless result.nil? || result == previous
      else
        result = record.public_send(row.fetch("name"))
      end
      valid = case row["type"]
              when /^\[/
                result.nil? || (result.is_a?(Array) && result.size == 2 && result.all? do |item|
                  if read["type"] == "bool?"
                    [true,false,nil].include?(item)
                  else
                    item.nil? || item.instance_of?(read["type"].delete_suffix("?").constantize)
                  end
                end)
              when "bool" then [true,false].include?(result)
              when "bool?" then [true,false,nil].include?(result)
              else result.nil? || result.instance_of?(row["type"].delete_suffix("?").constantize)
              end
      observations << {owner:,column:,key:,method: row["name"],step: index, observed: result.class.name, valid:}
    end
  end
end
File.open(output,"wx") { _1.write(JSON.pretty_generate(observations)) }
p observations.map { _1[:valid] }.tally
raise if observations.empty? || observations.any? { !_1[:valid] }
