# frozen_string_literal: true

module RailsFacts
  class Store
    def self.resolve_readers(job,disabled)
      entries = emit(job.db,job.boot,disabled,job.signatures)
      reads = entries.select { _1[:role] == "read" && _1[:type] }
      job.rows.each do |row|
        next unless row[:kind] == :column && row[:reason]
        owner,name = row.values_at(:owner,:name)
        runtime = row[:observed] or next
        next unless job.boot.dig(owner,"table") == job.db.models[owner][:table] &&
          job.boot.dig(owner,"columns")&.include?(name)
        next if disabled.include?("#{owner}.#{name}")
        if row[:reason] == :registration && runtime["attribute"] &&
            job.boot.dig(owner,"types",name) == "ActiveRecord::TypedStore::Type"
          fields = reads.select { _1[:owner] == owner && _1[:column] == name }
          next if fields.empty? || disabled.include?("store_container")
          proof = {fields:fields.map { _1[:site] },adapter:"ActiveRecord::TypedStore::Type",
                   deps:["typed_store","store_container","#{owner}.#{name}"]}
          type = "::ActiveRecord::TypedStore::TypedHash?"
        elsif row[:reason] == :boot_owner && !disabled.include?("store_shadow")
          found = reads.select { _1[:owner] == owner && _1[:name] == name }
          next unless found.one? && runtime["original"] == name && runtime["file"] == "active_record/store.rb" &&
            runtime["sha"] && runtime["sha"] == found.first[:evidence]["sha"] &&
            runtime["line"] == found.first[:evidence]["line"]
          found.first[:in_catalog] = true
          proof = {store:found.first,deps:["store_shadow"],physical_reader:false}
          type = found.first[:type]
        else
          next
        end
        row.merge!(type:,reason:nil,deps:row[:deps]+[proof])
        job.signatures[[owner,name]] = type
      end
      entries
    end

    def self.emit(db,boot,disabled,existing)
      rows = []
      db.models.each do |owner, model|
        model[:macros].each do |_,call,column,_|
          next unless call.name == :typed_store && Prism::BlockNode === call.block
          params = call.block.parameters&.parameters&.requireds
          next unless params&.one? && Prism::StatementsNode === call.block.body
          call.block.body.body.grep(Prism::CallNode).each do |item|
            next unless Prism::LocalVariableReadNode === item.receiver && item.receiver.name == params.first.name
            key = db.literal(item.arguments&.arguments&.first)
            next unless key
            matches = Array(boot.dig(owner,"stores")).select { |s| s["column"] == column && s["key"] == key && s["kind"] == item.name.to_s }
            entry = matches.first if matches.one?
            type = Catalog::TYPES[item.name]
            type = "::#{type}" if type && type != "bool"
            %w[read prior changed].each do |role|
              evidence = entry&.dig("roles",role)
              name = evidence&.fetch("name")
              deps = ["typed_store", "#{owner}.#{column}", "#{owner}.#{column}.#{key}", role]
              expected = role == "read" ? "activerecord" : "activerecord-typedstore"
              reason = :registration unless evidence && evidence["gem"] == expected && !entry["array"] && type
              reason ||= :revoked if (deps & disabled).any?
              reason ||= :collision if existing.key?([owner,name]) && existing[[owner,name]] != "#{type}?"
              result = role == "changed" ? "bool" : "#{type}?"
              rows << {owner:, column:, key:, name:, deps:, role:, evidence:, site: db.site(model[:site][:path],item),
                       reason:, type: reason ? nil : result, verified: false}
            end
          end
        end
      end
      history = rows.select { _1[:role] == "read" && _1[:type] }.flat_map do |read|
        field = read[:name]
        scalar = read[:type]
        pair = "[#{scalar}, #{scalar}]?"
        {
          "change" => ["#{field}_change",pair],
          "saved_change" => ["saved_change_to_#{field}",pair],
          "saved_changed" => ["saved_change_to_#{field}?", "bool"],
          "before_last_save" => ["#{field}_before_last_save",scalar]
        }.map do |role,(name,result)|
          runtime = boot.dig(read[:owner],"methods",name)
          deps = read[:deps] + ["store_history",role]
          reason = :origin unless runtime && runtime["file"] == "active_record/store.rb" &&
            runtime["sha"] && runtime["sha"] == read[:evidence]["sha"] && runtime["original"] == name
          reason ||= :collision if existing.key?([read[:owner],name])
          reason ||= :revoked if (deps & disabled).any?
          read.merge(name:,role:,deps:,runtime:,reason:,type: reason ? nil : result,
                     assumes:"standard Rails store history and typed values on both sides of each change")
        end
      end
      restores = rows.select { _1[:role] == "read" && _1[:type] }.map do |read|
        owner,field = read.values_at(:owner,:name)
        name = "restore_#{field}!"
        prior = rows.find { _1[:owner] == owner && _1[:name] == "#{field}_was" && _1[:type] }
        runtime = boot.dig(owner,"methods",name)
        writer = boot.dig(owner,"methods","#{field}=")
        deps = (read[:deps] + Array(prior&.dig(:deps)) + ["restore","#{owner}.#{field}="]).uniq
        reason = :origin unless prior && runtime && writer &&
          runtime["file"] == "active_record/typed_store/extension.rb" && runtime["original"] == name &&
          runtime["sha"] && runtime["sha"] == prior[:evidence]["sha"] &&
          writer["file"] == "active_record/store.rb" && writer["original"] == "#{field}=" &&
          writer["sha"] && writer["sha"] == read[:evidence]["sha"]
        reason ||= :collision if existing.key?([owner,name])
        reason ||= :revoked if (deps & disabled).any?
        read.merge(name:,role:"restore",deps:,runtime:,writer:,prior:prior&.dig(:evidence),reason:,
                   type:reason ? nil : read[:type],
                   assumes:"restore sends prior to standard store writer returning argument or nil")
      end
      rows + history + restores
    end
  end
end
