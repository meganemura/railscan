# frozen_string_literal: true
require_relative "map_observation"

# Only a closed private experiment. A nominal relation does not by
# itself prove that the object will never yield a record.
module EmptyEnumeration
  module_function

  def refine(cache,source,raw,entry)
    proof = cache[:proof]
    return unless proof[:boot] && proof[:boot] == entry[:boot] && proof[:spine][:source] == Digest::SHA256.hexdigest(source)
    return unless entry[:sealed] && entry[:standard] && entry[:unmodified] && entry[:only_map]
    return unless cache[:extra].empty? && cache[:writes].size == 2 && cache[:values] == proof[:normal].sort
    empty = proof[:helper].last
    return unless entry[:targets] == empty && (cache[:values]-empty) == [proof[:spine][:normal]]
    return unless cache[:writes].any? { |site,types| site == proof[:helper][2] && types == empty }
    cls = Prism.parse(source).value.statements.body.first
    methods = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
    reader = methods.find { _1.name == cache[:reader] }
    call = reader.body.body.first.value
    return unless RelationSpine.ordinary?(call) && !call.receiver && !call.arguments && call.name == proof[:spine][:method]
    nodes = SpineExits.subtree(cls)
    return if nodes.grep(Prism::InstanceVariableReadNode).any? { _1.name == cache[:field] }
    observations = MapObservation.trace(cls,cache[:reader]) or return
    sites = observations.map { _1[:site] }
    restricted = cache[:values].map { |type| empty.include?(type) ? "(#{type} & ::Enumerable[bot])" : type }
    pattern = /^(  def #{Regexp.escape(cache[:reader].to_s)}: .* -> )#{Regexp.escape("("+cache[:values].join(" | ")+")")}$/
    return unless raw.lines.grep(pattern).one?
    text = raw.sub(pattern) { $1+"("+restricted.join(" | ")+")" }
    {text:,sites:,entry:,requires:"closed map-only observations, normal standard none with no escaping mutation, no inference for other Enumerable operations"}
  end
end
