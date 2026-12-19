# frozen_string_literal: true

module ExternalInputs
  def external_inputs(facts)
    exports = ENV["EXPORTS"] ? JSON.parse(File.read(ENV.fetch("EXPORTS"))) : []
    schema = File.read("#{@root}/db/schema.rb")
    rows.each do |r|
      next unless r[:params].one? && r[:types].first == "untyped"
      owner,_,name = r[:key]
      arg = r[:params].first
      next unless arg.match?(/\A\w+\z/)
      if name == :cast && r[:body] == "super&.upcase"
        ns = facts["namespaces"].find { "::#{_1['name']}" == owner }
        sites = facts["models"].flat_map do |m|
          m["attributes"].select { "::#{_1["type"]}" == owner }.map { [m["table"],_1["name"]] }
        end
        if ns && ns["superclass"] == "ActiveModel::Type::String" && sites.any? && sites.all? { |t,f| string_column?(schema,t,f) }
          request(r,0,"::String?","registered string codec",
                  [sites,Digest::SHA256.hexdigest(schema),"only database string/null domain, also on assignment and direct calls"])
        end
      end
      if r[:body] == "new(#{arg})" && r[:types].last == "::ActiveModel::Errors"
        path = "#{@source}/active_model/errors.rbs"
        if File.file?(path) && File.readlines(path).any? { _1.strip == "extend #{owner}" }
          request(r,0,"::ActiveModel::Validations","error container client",
                  [Digest::SHA256.file(path).hexdigest,"client uses ActiveModel validation mixin, not arbitrary error bases"])
        end
      end
      call = r[:node].body
      next unless call.is_a?(Prism::StatementsNode) && call.body.one?
      send = call.body.first
      next unless send.is_a?(Prism::CallNode) && send.arguments&.arguments&.map(&:slice) == [arg] &&
                  !send.block && !send.safe_navigation?
      receivers = if send.receiver
                    path = send.receiver.slice
                    [path, [*owner.delete_prefix("::").split("::")[0...-1],path].join("::")]
                  else
                    sets = facts["views"].select { _1["helpers"].include?(owner.delete_prefix("::")) }.map { _1["helpers"] }
                    sets.reduce(:&) || []
                  end
      targets = exports.select { receivers.include?(_1["target"]) && _1["selector"] == send.name.to_s && _1["singleton"] == !!send.receiver }
      next unless targets.one?
      fact = targets.first
      path = File.join(@root,fact.fetch("file"))
      raise unless Digest::SHA256.file(path).hexdigest == fact.fetch("sha")
      node = Prism.parse_file(path).value.breadth_first_search do |n|
        n.is_a?(Prism::DefNode) && n.location.start_line == fact["line"] && n.name == send.name
      end
      next unless node && node.parameters&.requireds&.one?
      input = node.parameters.requireds.first.name
      demand = node.body.breadth_first_search do |n|
        (n.is_a?(Prism::CallNode) && n.name == :to_s && n.receiver&.slice == input.to_s) ||
          (n.is_a?(Prism::EmbeddedStatementsNode) && n.statements.slice == input.to_s)
      end
      next unless demand
      request(r,0,"::_ToS","string conversion protocol",
              [fact,demand.slice,"binding and helper chain stable; ordinary String-valued to_s, not a nominal type"])
    end
  end

  def string_column?(schema,table,field)
    table_node = Prism.parse(schema).value.breadth_first_search do |node|
      node.is_a?(Prism::CallNode) && node.name == :create_table && node.arguments.arguments.first.slice == table.dump
    end
    table_node && table_node.block.body.body.any? do |n|
      n.is_a?(Prism::CallNode) && n.name == :string && n.arguments.arguments.first.slice == field.dump
    end
  end
end
