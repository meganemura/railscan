# frozen_string_literal: true
require_relative "option_lookup"
require_relative "option_phase_case"
require "json"

module OptionStorage
  module_function
  def join(source,boot,inputs,sites,builder,closed:,disjoint:{})
    return {} unless closed && !sites.empty? && inputs.size == sites.size && sites.uniq.size == sites.size
    ast = Prism.parse(source)
    return {} unless ast.success?
    exprs = [ast.value]
    exprs.each { exprs.concat(_1.compact_child_nodes) }
    calls = exprs.grep(Prism::CallNode)
    constructions = calls.select { _1.name == :new }.reject do |node|
      hit = disjoint[node.location.start_offset]
      hit && hit[:boot] == boot && hit[:source] == Digest::SHA256.hexdigest(source) &&
        hit[:distinct] == true && hit[:target] == "::#{node.receiver&.slice}.new" && hit[:id]
    end
    return {} unless constructions.map { _1.location.start_offset }.sort == sites.sort
    fields = {}
    inputs.each do |input|
      proof = OptionPhase.derive(source,boot,input) or return {}
      match = proof.fetch(:match)
      fields[match[:field]] = match.fetch(:input).last
    end
    return {} unless inputs.map { _1[:allocation] || _1[:start] }.sort == sites.sort
    fields.filter_map do |field,key|
      name = field.to_s.delete_prefix("@")
      contexts = inputs.to_h do |input|
        next [input[:allocation] || input[:start],nil] unless input[:literal_unchanged] == true && input[:lookup_id] == "Hash#[]"
        lookup = input.merge(inspect_field:name,stable:[input[:stable].first,key])
        [input[:allocation] || input[:start],OptionLookup.prove(source,boot,lookup,builder)]
      end
      summary = OptionLookup.aggregate(contexts,sites,closed:true) or next
      results = contexts.values.map { _1.fetch(:phase).fetch(:result) }.uniq.sort
      type = "(#{(results+["nil"]).join(" | ")})"
      RBS::Parser.parse_type(type)
      [field,{status: :conditional,summary:,type:,disjoint:,premise:"closed fresh literal entries, all keys stable, no other writer, allocation permitted"}]
    end.to_h
  end

  def emit(raw,proofs,boot:,source:)
    declarations = RBS::Parser.parse_signature(raw).last
    return unless declarations.one? && RBS::AST::Declarations::Class === declarations.first
    owner = declarations.first.name.to_s.delete_prefix("::")
    digest = Digest::SHA256.hexdigest(source)
    candidate = raw.dup
    proofs.each do |field,proof|
      entries = proof.fetch(:summary).fetch(:inputs).values
      return unless entries.any? && entries.all? { |e| e.dig(:phase,:match,:field) == field &&
        e.dig(:phase,:edge).values_at(:owner,:boot,:sha) == [owner,boot,digest] }
      type = proof.fetch(:type)
      reader = Regexp.escape(field.to_s.delete_prefix("@"))
      pattern = /^(  def #{reader}: \(\) \?\{ \(\?\) -> untyped \} -> )untyped$/
      return if candidate.match?(/^  #{Regexp.escape(field.to_s)}:/) || candidate.scan(pattern).size != 1
      candidate.sub!(pattern) { "  #{field}: #{type}\n"+$1+type }
    end
    RBS::Parser.parse_signature(candidate)
    candidate
  end
end

module OptionStorage
  module_function

  # Constructor overloads refine only the key guaranteed by each record.
  # Extra keys are possible. Never specialize them to their defaults.
  def generic(raw,proofs,boot:,source:)
    body = emit(raw,proofs,boot:,source:) or return
    cls = RBS::Parser.parse_signature(raw).last.first
    owner = cls.name.to_s
    return unless cls.type_params.empty?
    init = body.lines.grep(/^  def initialize:/)
    return unless init.one? && init.first.include?("(::Hash[::Symbol, ::String] data)")
    bounds = []
    names = []
    alternatives = []
    proofs.each_with_index do |(field,proof),index|
      name = "Choice#{index}"
      names << name
      bounds << "#{name} < #{proof[:type]} = #{proof[:type]}"
      entries = proof[:summary][:inputs].values
      match = entries.first[:phase][:match]
      arg,key = match[:input]
      return unless key.match?(/\A[a-z_]\w*\z/) && arg
      all = "(#{match[:values].map { ":#{_1}" }.join(' | ')})"
      alternatives << all
      body = body.sub(/(def #{Regexp.escape(field.to_s.delete_prefix("@"))}: .* -> ).*$/) { $1+name }
    end
    overloads = proofs.each_with_index.flat_map do |(_,proof),index|
      proof[:summary][:inputs].values.filter_map do |e|
        next unless e[:reached]
        key = e[:phase][:match][:input].last
        choice = alternatives.dup
        choice[index] = e[:normal]
        key_type = e[:phase][:exact][:value].inspect
        "({ #{key}: #{key_type} }) -> #{owner}[#{choice.join(', ')}]"
      end
    end
    overloads << "(::Hash[::Symbol, ::String]) -> #{owner}[#{alternatives.join(', ')}]"
    header = "class #{owner}[#{bounds.join(', ')}]\n  def self.new: #{overloads.join("\n              | ")}"
    candidate = body.sub(/^class #{Regexp.escape(owner)}$/) { header }
    RBS::Parser.parse_signature(candidate)
    candidate
  end
end
