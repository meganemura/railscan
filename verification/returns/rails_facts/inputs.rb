# frozen_string_literal: true

module RailsFacts
  # Optional artifacts are produced by the existing booted research passes.
  class Inputs
    attr_reader :records, :fields, :disabled, :digests
    def initialize(db, boot, paths, disabled)
      @records, @fields, @disabled, @digests = {}, {}, disabled, {}
      paths.each do |path|
        json = File.read(path)
        digest = Digest::SHA256.hexdigest(json)
        digests[File.basename(path)] = digest
        data = JSON.parse(json)
        Array(data["facts"]).each do |f|
          source = f.fetch("source")
          model = source.fetch("model")
          key = f.fetch("column")
          next unless source["column"] == key && f["model"] == "::#{model}"
          next unless db.sources[source["path"]] == source["sha"] && db.sources[source["cast_file"]] == source["cast_sha"]
          next unless boot.dig(model,"types",key) == source["adapter"]
          register(model,key,f.fetch("product"),digest,:adapter)
        end
        Array(data["rows"]).each do |f|
          if f["projection"] && !f["held"]
            next unless db.sources.value?(f["sha"]) && f["type"].match?(/\A::[\w:]+\z/)
            target = f["type"].delete_prefix("::")
            next unless db.models.key?(target) && !disabled.include?("fields")
            fields[[f["owner"],f["variable"]]] = [target,nil]
          elsif f["state"] == "warm" && !f["association"] && f["product"]
            model, key = f.values_at("model","column")
            next unless f["receiver"] == "::#{model}" && boot.dig(model,"types",key)
            next unless File.file?(f["reader"].first) && db.sources.value?(Digest::SHA256.file(f["reader"].first).hexdigest)
            register(model,key,f["product"],digest,:factory)
          end
        end
      end
    end

    def register(model,key,product,digest,rule)
      return if disabled.include?(rule.to_s) || disabled.include?("#{model}.#{key}")
      raise "conflicting input" if records.key?([model,key])
      records[[model,key]] = {product:,digest:,rule:}
    end
  end
end
