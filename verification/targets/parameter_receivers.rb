# frozen_string_literal: true

# Read two saved runs. A matching parameter is evidence of a link,
# not proof that the body switch changed only that parameter.
require "json"
require "prism"

module ParameterReceivers
  module_function

  def read(path) = JSON.parse(File.read(path))

  def calls(root, document = nil)
    (document || read("#{root}/calls-after.json")).fetch("files").flat_map do |file|
      Array(file["calls"]).map do |call|
        [[file.fetch("path"), call.fetch("start"), call.fetch("end"), call["method_name"]], call]
      end
    end.group_by(&:first)
  end

  def slot(params, name)
    return unless params

    { "required" => params.requireds, "optional" => params.optionals, "post" => params.posts }.each do |kind, list|
      index = list.index { _1.respond_to?(:name) && _1.name == name }
      return [kind, index] if index
    end
    kw = params.keywords.find { _1.name == name }
    return [kw.is_a?(Prism::RequiredKeywordParameterNode) ? "keyword" : "optional_keyword", name.to_s] if kw
    return "rest" if params.rest.respond_to?(:name) && params.rest.name == name
    return "keyword_rest" if params.keyword_rest.respond_to?(:name) && params.keyword_rest.name == name
    return "block" if params.block&.name == name
  end

  def position(loc)
    [{ "line" => loc.start_line, "column" => loc.start_character_column },
     { "line" => loc.end_line, "column" => loc.end_character_column }]
  end

  # Only direct local reads count. A nested block may shadow the name,
  # and a write or a guard can supply another type for the same local.
  def references(file)
    tree = Prism.parse_file(file)
    return {} unless tree.success?
    found = {}
    walk = lambda do |node, method, hidden, nested|
      case node
      when Prism::DefNode
        method, hidden, nested = node, [], false
      when Prism::BlockNode, Prism::LambdaNode
        hidden += node.locals
        nested = true
      when Prism::CallNode
        value = node.receiver
        if method && value.is_a?(Prism::LocalVariableReadNode) && !hidden.include?(value.name)
          input = slot(method.parameters, value.name)
          if input
            direct = method.body.is_a?(Prism::StatementsNode) && method.body.body == [node] && !node.arguments && !node.block
            found[[*position(node.location), node.name.to_s]] =
              [method.name.to_s, input, value.name.to_s, !nested && direct, position(value.location)]
          end
        end
      end
      node.compact_child_nodes.each { walk.call(_1, method, hidden, nested) }
    end
    walk.call(tree.value, nil, [], false)
    found
  end

  def classify(site, before, after, reference, comparison)
    row = { site: site, status: "missing" }
    return row unless before.one? && after.one?
    old, current = before.first.last, after.first.last
    return row unless old["kind"] == "untyped" && current["kind"] == "typed"
    return row.merge(status: "other") unless old.dig("receiver", "node") == "lvar"
    return row unless reference

    method, input, name, direct, location = reference
    receiver = Array(old["receiver_chain"]).first
    return row unless receiver && [receiver["start"], receiver["end"]] == location
    context = receiver["context"]
    return row unless context && context["method_name"] == method && context["class_name"]
    owner = context["class_name"]
    single = context["self_type"] == "singleton(#{owner})"
    key = "#{owner}#{single ? "." : "#"}#{method}"
    row.merge!(method: key, slot: input, parameter: name)
    slots = comparison.fetch("slots").select { _1["method"] == key && _1["slot"] == input }
    return row unless slots.one?
    off, on = slots.first.values_at("off", "on")
    return row if [off, on].any? { !%w[typed untyped].include?(_1["status"]) }

    accepted = comparison.fetch("decisions").fetch("accepted").select do |decision|
      decision.values_at("owner", "method", "parameter") == [owner, method, name]
    end
    linked = direct && input.is_a?(Array) && %w[required keyword post].include?(input.first) && !single && context["self_type"] == owner &&
      off["status"] == "untyped" && on["status"] == "typed" && on["type"] &&
      accepted.one? && accepted.first["type"] == on["type"] && current["receiver_type"] == on["type"]
    row.merge(status: linked ? "matched" : "mixed")
  end

  def report(root, documents: nil)
    comparison = read("#{root}/parameter-comparison.json")
    return { status: "missing" } unless comparison["status"] == "complete"
    other = "#{root}/parameters-on"
    off, on = calls(root, documents&.first), calls(other, documents&.last)
    sources = {}
    rows = comparison.fetch("calls").filter_map do |change|
      next unless change.fetch("off").include?("untyped") && change.fetch("on").include?("typed")
      site = change.fetch("site")
      path = site.first
      sources[path] ||= begin
        file = "#{root}/app/#{path}"
        copy = "#{other}/app/#{path}"
        File.file?(file) && File.file?(copy) && File.binread(file) == File.binread(copy) ? references(file) : {}
      end
      classify(site, off.fetch(site, []), on.fetch(site, []), sources[path][site.drop(1)], comparison)
    end
    groups = rows.group_by { _1.values_at(:method, :slot, :status) }
    { status: "complete", counts: rows.map { _1[:status] }.tally, sites: rows,
      groups: groups.map { |(method, slot, status), values| { method: method, slot: slot, status: status, count: values.size } } }
  rescue Errno::ENOENT, JSON::ParserError, KeyError
    { status: "missing" }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: parameter_receivers.rb <own folder>" unless ARGV.one?
  puts JSON.pretty_generate(ParameterReceivers.report(ARGV.first))
end
