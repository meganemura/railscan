# frozen_string_literal: true

module RailsFacts
  module StoreWriters
    module_function

    def emit(dest,stores,boot,disabled,existing)
      rows = stores.filter_map do |row|
        next unless row[:role] == "read" && row[:type]
        owner = row[:owner]
        name = "#{row[:name]}="
        writer = boot.dig(owner,"methods",name)
        deps = row[:deps] + ["store_writer","#{owner}.#{name}"]
        reason = :origin unless writer && writer["file"] == "active_record/store.rb" &&
          writer["original"] == name && writer["sha"] && writer["sha"] == row[:evidence]["sha"]
        reason ||= :collision if existing.key?([owner,name])
        reason ||= :revoked if (deps & disabled).any?
        row.merge(name:,role:"writer",deps:,writer:,reason:,type:reason ? nil : "[Value] (Value) -> Value?",
                  assumes:"HashAccessor writes the supplied value or skips an equal value. Normal returns only.")
      end
      text = rows.select { _1[:type] }.group_by { _1[:owner] }.map do |owner,entries|
        body = entries.map { |r| "  def #{r[:name]}: #{r[:type]}" }
        "class ::#{owner}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/store_writers.json",JSON.pretty_generate(rows))
      File.write("#{dest}/store_writers.rbs",text)
    end
  end
end
