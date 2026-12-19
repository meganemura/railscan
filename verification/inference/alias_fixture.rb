# frozen_string_literal: true

require_relative "alias_frames"

module AliasFixture
  Solver = Inference::AliasFrames
  # Closed synthetic worlds only. Production analysis cannot infer
  # completeness or method stability from declarations alone.
  def assumed_closed(source, names)
    definitions = Prism.parse(source).value.statements.body.to_h { |d| [d.name, d] }
    digest = Digest::SHA256.hexdigest(source)
    result = {}
    add = lambda do |site, target|
      next unless names.include?(target) && definitions.key?(target)
      offset = definitions.fetch(target).location.start_offset
      result[site] = Solver::Witness.new(site, target, offset, digest, true, true)
    end
    definitions.each do |name, definition|
      add.call([:entry, name], name)
      queue = [definition.body]
      queue.each do |node|
        add.call([name, node.location.start_offset], node.name) if node.is_a?(Prism::CallNode)
        queue.concat(node.compact_child_nodes)
      end
    end
    result
  end
end
