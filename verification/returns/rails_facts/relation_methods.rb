# frozen_string_literal: true

module RailsFacts
  module RelationMethods
    module_function

    def emit(job,dest,disabled)
      rows = []
      job.db.models.each do |owner,m|
        m[:body].grep(Prism::DefNode).each do |definition|
          next unless Prism::SelfNode === definition.receiver && !definition.parameters
          method = "self.#{definition.name}"
          site = job.db.site(m[:site][:path],definition)
          runtime = job.boot.dig(owner,"methods",method)
          row = {owner:,method:,site:,runtime:,verified:false,reason: :origin}
          rows << row
          next unless runtime && runtime["sha"] == site[:sha] && runtime["line"] == site[:line] &&
            runtime["original"] == definition.name.to_s && runtime["file"]&.end_with?("/#{site[:path]}")
          row[:reason] = :body
          next unless Prism::StatementsNode === definition.body && definition.body.body.one?
          expr = definition.body.body.first
          base = ["relation_methods", "#{owner}.#{definition.name}"]
          next unless Prism::CallNode === expr && !expr.safe_navigation? && !expr.block
          if %i[count sum minimum maximum average].include?(expr.name)
            result = job.rows.find { |r| r[:kind] == :calculation && r[:site][:path] == site[:path] &&
              r[:site][:offset] == expr.location.start_offset && r[:expression] == expr.slice }
            next unless result && result[:type]
            deps = base + ["query.#{expr.name}"]
            row.merge!(deps:,calculation: result,reason: :revoked)
            row.merge!(reason:nil,type:result[:type]) if (disabled & deps).empty?
            next
          end
          if expr.name == :to_h && !expr.arguments && Prism::CallNode === expr.receiver
            pluck = expr.receiver
            next unless pluck.name == :pluck && !pluck.receiver && !pluck.block
            args = pluck.arguments&.arguments
            next unless args&.size == 2 && args.all? { Prism::SymbolNode === _1 }
            fields = args.map(&:unescaped)
            types = fields.map { job.columns[[owner,_1]] }
            next unless types.all?
            deps = base + ["query.pluck","Array.to_h"] + fields.map { "#{owner}.#{_1}" }
            row.merge!(deps:,fields:,types:,assumes: "database values follow declared column types",reason: :revoked)
            row.merge!(reason:nil,type:"::Hash[#{types.join(', ')}]") if (disabled & deps).empty?
            next
          end
          chain = []
          while Prism::CallNode === expr && !expr.block && !expr.safe_navigation? &&
              (Query::KEEP + %i[group regroup]).include?(expr.name)
            break if expr.name == :extending
            chain.unshift(expr.name)
            expr = expr.receiver
          end
          next if expr || chain.empty? || chain.first == :not
          model, keys = job.query.resolve(definition.body,owner,{},true)
          next unless model == owner && keys
          deps = base + chain.map { "query.#{_1}" }
          row.merge!(chain:,keys:,deps:,assumes: "standard Rails query dispatch and unscoped entry", reason: :revoked)
          next if (disabled & deps).any?
          row.merge!(reason:nil,type:"::#{model}::ActiveRecord_Relation")
        end
      end
      text = rows.select { _1[:type] }.group_by { _1[:owner] }.map do |owner,entries|
        body = entries.map { |entry| "  def #{entry[:method]}: () -> #{entry[:type]}" }
        "class ::#{owner}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/relation_methods.rbs",text)
      File.write("#{dest}/relation_methods.json",JSON.pretty_generate(rows))
    end
  end
end
