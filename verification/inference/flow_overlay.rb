# frozen_string_literal: true

# Preserve the generated class, its method shape and its inclusion in
# interfaces. Never make an entire namespace disappear by redeclaring it.
module FlowOverlay
  def of(...)
    files = super
    files.transform_values do |text|
      next text unless OVERLAY.any? { |r| text.include?("def #{r['singleton'] ? 'self.' : ''}#{r.fetch('selector')}:") }
      edits = []
      RBS::Parser.parse_signature(text).last.each do |decl|
        next unless decl.respond_to?(:members)
        owner = decl.name.to_s.delete_prefix("::")
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          rows = OVERLAY.select { _1.values_at("target","singleton","selector") == [owner,m.kind == :singleton,m.name.to_s] }
          next unless rows.one? && m.overloads.one?
          loc = m.overloads.first.method_type.type.return_type.location
          edits << [loc.start_pos,loc.end_pos,rows.first.fetch("type")] if loc.source == "untyped"
        end
      end
      next text if edits.empty?
      copy = text.dup
      edits.sort.reverse_each do |a,b,type|
        raise unless copy[a...b] == "untyped"
        copy[a...b] = type
      end
      RBS::Parser.parse_signature(copy)
      copy
    end
  end
end
