# frozen_string_literal: true
require_relative "map_observation"

module EmptyMap
  module_function

  def project(source,cache,signatures,closed:)
    return unless closed && cache[:extra].empty? && cache[:proof][:spine][:source] == Digest::SHA256.hexdigest(source)
    # This narrower case has no second producer. Every non-array arm
    # comes from the single verified empty-relation write.
    proof = cache[:proof]
    return unless cache[:writes].size == 2 && cache[:writes].any? { |site,types| site == proof[:helper][2] && types == proof[:helper].last }
    return unless cache[:values] == proof[:normal].sort
    cls = Prism.parse(source).value.statements.body.first
    methods = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
    reader = methods.find { _1.name == cache[:reader] }
    call = reader.body.body.first.value
    return unless RelationSpine.ordinary?(call) && call.name == proof[:spine][:method] && !call.receiver && !call.arguments
    observations = MapObservation.trace(cls,cache[:reader]) or return
    matches = observations.filter_map do |row|
      next unless row[:terminal]
      expr = row[:call]
      next unless Prism::BlockArgumentNode === expr.block && Prism::SymbolNode === expr.block.expression
      [row[:method],expr.block.expression.unescaped,expr.message_loc.start_offset,row[:forward]]
    end
    return unless matches.one?
    method,getter,site,forward = matches.first
    model = proof[:spine][:normal][/\A::Array\[::(\w+)\]\z/,1] or return
    file = signatures.fetch(model)
    decls = file.lines.grep(/^  def #{Regexp.escape(getter)}: /)
    return unless decls.one? && decls.first.match?(/^  def #{Regexp.escape(getter)}: \(\) -> bool$/)
    {status: :conditional,cache:,method:,getter:,site:,forward:,chains:observations.map { _1[:chain] },model:,declaration:decls.first,signature:Digest::SHA256.hexdigest(file),
     result:"::Array[bool]",requires:"exact generated predicate, none still empty, standard map and Symbol#to_proc, no alias mutation"}
  end
end
