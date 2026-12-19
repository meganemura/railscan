# frozen_string_literal: true
# Solve columns independently. A missing or unexpected argument shape
# invalidates the whole mapping. A value gap affects only its column.
module DeliveryKeywords
  module_function
  def default(node)
    case node
    when Prism::IntegerNode then "::Integer"
    when Prism::StringNode then "::String"
    when Prism::TrueNode then "true"
    when Prism::FalseNode then "false"
    when Prism::NilNode then "nil"
    end
  end

  def derive(params,calls,models)
    positional,keywords = params.partition { Prism::RequiredParameterNode === _1 }
    return DeliveryDomains.derive(params,calls,models) if keywords.empty?
    empty = Array.new(params.length)
    return empty if calls.empty? || params != positional+keywords
    return empty unless keywords.all? { Prism::RequiredKeywordParameterNode === _1 || Prism::OptionalKeywordParameterNode === _1 }
    required = keywords.grep(Prism::RequiredKeywordParameterNode).map { _1.name.to_s }
    accepted = keywords.map { _1.name.to_s }
    return empty unless calls.all? do |c|
      c.name == "perform_later" && c.kind == "typed" && !c.spread && c.arguments.size == positional.size &&
        c.reached == ["::ActiveJob::Enqueuing::ClassMethods#perform_later"] &&
        (required-c.keywords.keys).empty? && (c.keywords.keys-accepted).empty?
    end
    args = DeliveryDomains.derive(positional,calls.map { _1.with(keywords:{}) },models)
    args + keywords.map do |kw|
      values = calls.select { _1.keywords.key?(kw.name.to_s) }.map { DeliveryDomains.input(_1.keywords.fetch(kw.name.to_s),models) }
      values << default(kw.value) if Prism::OptionalKeywordParameterNode === kw
      next if values.empty? || values.include?(nil) || values.uniq == ["nil"]
      next "bool" if (values-%w[true false bool]).empty? && (values.include?("bool") || values.uniq.size > 1)
      values.uniq.sort.join(" | ")
    end
  end
end
