# frozen_string_literal: true

module NormalDomains
  def normal_flows
    if ENV["AGGREGATES"]
      exported = JSON.parse(File.read(ENV.fetch("AGGREGATES")))
      rows.each do |r|
        next unless r[:types] == ["untyped"]
        candidates = exported.select do |x|
          x["rule"] == "rails.has_many.where.sum" && x["sha"] == r[:sha] && x["file"] == r[:path] &&
            x["line"] == r[:site][0] && ["::#{x['target']}",x["singleton"] ? :singleton : :instance,x["selector"].to_sym] == r[:key]
        end
        next unless candidates.one? && Inventory.concrete?(candidates.first.fetch("type"))
        change(r,r[:member].overloads.first.method_type.type.return_type.location,candidates.first.fetch("type"),
               "1523 conditional aggregate",candidates + ["no grouping, stable schema, codec and scoping"])
      end
    end
    return unless ENV["CABLE"]
    profile = JSON.parse(File.read(ENV.fetch("CABLE")))
    return unless profile["executor"] == "Concurrent::ThreadPoolExecutor"
    rows.each do |r|
      next unless r[:types] == ["untyped"] && r[:key][1] == :instance
      next unless profile.fetch("channels").include?(r[:key].first.delete_prefix("::"))
      body = r[:node].body
      next unless body.is_a?(Prism::StatementsNode) && body.body.one?
      call = body.body.first
      next unless call.is_a?(Prism::CallNode) && call.name == :stream_for && !call.receiver && !call.block
      next unless call.arguments&.arguments&.one? && call.arguments.arguments.first.is_a?(Prism::CallNode)
      @cable = true
      change(r,r[:member].overloads.first.method_type.type.return_type.location,
             "::Concurrent::ThreadPoolExecutor?","normal stream exits",[profile,r[:sha]])
    end
  end

  def cable_declarations(dest)
    return unless @cable
    file = "#{dest}/conditional_executor.rbs"
    raise if File.exist?(file)
    File.write(file,"module ::Concurrent\nend\nclass ::Concurrent::ThreadPoolExecutor\nend\n")
    RBS::Parser.parse_signature(File.read(file))
  end
end
