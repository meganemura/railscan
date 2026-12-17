# frozen_string_literal: true

# Recover normal exits hidden by simultaneous probes. A missing branch
# contributes nil. A missing proof blocks the entire method.
require_relative "rescue_exits"

module OwnResults
  class ExitConstraints < RescueExits
    # Require the same call sites, preserving each known dispatch and
    # result. A gain elsewhere cannot compensate for a lost position.
    def self.preserves?(before, after)
      sites = lambda do |doc|
        doc.fetch("files").flat_map do |file|
          Array(file["calls"]).map do |call|
            [[file["path"], call["start"], call["end"], call["method_name"]], call]
          end
        end
      end
      old = sites.call(before)
      fresh = sites.call(after)
      return false unless old.map(&:first).tally == fresh.map(&:first).tally

      [false, true].all? do |exact|
        known = lambda do |rows|
          rows.filter_map do |site, call|
            next unless call["kind"] == "typed"
            next if exact && call["return_type"] == "untyped"
            [site, call["method_decls"], exact && call["return_type"]]
          end.tally
        end
        counts = known.call(fresh)
        known.call(old).all? { |key, n| counts.fetch(key, 0) >= n }
      end
    end

    def initialize(app, document)
      super
      @unique = document.fetch("files").map { _1.fetch("path") }.tally
    end

    def solve(path, method)
      file = @files[path]
      return unless @unique[path] == 1 && file["status"] == "typed"
      return unless method.body.is_a?(Prism::StatementsNode)

      # Only top-level guard returns and structural tail returns are
      # consumed below. Reject an escape hidden in any other expression.
      prefix = method.body.body.dup
      tail = prefix.pop
      values = []
      prefix.each do |statement|
        next unless OwnResults.early_exit?(statement)

        return unless statement.is_a?(Prism::IfNode) || statement.is_a?(Prism::UnlessNode)
        return if alternate(statement) || OwnResults.early_exit?(statement.predicate)
        arm = statement.statements&.body
        return unless arm&.one? && arm.first.is_a?(Prism::ReturnNode)

        values.concat(leaves(arm.first))
      end
      values.concat(leaves(tail))
      exits = values.map do |node|
        return if node && OwnResults.early_exit?(node)

        case node
        when nil, Prism::NilNode then [:literal, "nil"]
        when Prism::StringNode, Prism::InterpolatedStringNode then [:literal, "::String"]
        when Prism::IntegerNode then [:literal, "::Integer"]
        when Prism::TrueNode then [:literal, "true"]
        when Prism::FalseNode then [:literal, "false"]
        else
          # A declaration may say nothing about out-of-domain inputs.
          return unless node.is_a?(Prism::CallNode) && !node.arguments
          send_at(file, node) or return
        end
      end
      types = exits.map(&:last) - ["bot"]
      [exits, OwnResults.union(types)] unless types.empty?
    end

    def proposals(source, methods, typed)
      proposals = {}
      source.defs.group_by { |_, facts| facts.path unless facts == :twice }.each do |path, entries|
        next unless path
        keys = entries.map(&:first).to_set - typed.keys
        next if keys.empty?

        tree = Prism.parse_file(File.join(@app, path))
        next unless tree.success?
        tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
          next unless klass.constant_path.is_a?(Prism::ConstantReadNode) && klass.body.is_a?(Prism::StatementsNode)
          klass.body.body.grep(Prism::DefNode).each do |method|
            next if method.receiver || method.name == :initialize || method.name.to_s.end_with?("=")

            key = "::#{klass.constant_path.name}##{method.name}"
            line = methods[key]
            next unless keys.include?(key) && line && !line.overloaded && line.text.end_with?(" -> untyped\n")
            proof = solve(path, method)
            proposals[key] = proof if proof
          end
        end
      end
      proposals
    end

    private

    def alternate(node)
      node.is_a?(Prism::UnlessNode) ? node.else_clause : node.subsequent
    end

    # Leave unsupported expressions intact. They cannot match a typed
    # call at the same span. Never drop an unrecognised arm.
    def leaves(node)
      case node
      when Prism::StatementsNode
        return [node] if node.body[0...-1].any? { OwnResults.early_exit?(_1) }
        leaves(node.body.last)
      when Prism::ElseNode
        leaves(node.statements)
      when Prism::IfNode, Prism::UnlessNode
        return [node] if OwnResults.early_exit?(node.predicate)
        leaves(node.statements) + leaves(alternate(node))
      when Prism::CaseNode
        return [node] if node.predicate && OwnResults.early_exit?(node.predicate)
        arms = node.conditions.flat_map do |arm|
          return [node] if arm.conditions.any? { OwnResults.early_exit?(_1) }
          leaves(arm.statements)
        end
        arms + leaves(node.else_clause)
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        args.size <= 1 ? leaves(args.first) : [node]
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
        leaves(node.value)
      when Prism::CallNode
        if node.attribute_write? && !node.safe_navigation? && !node.block && !OwnResults.early_exit?(node)
          rhs = node.arguments&.arguments&.last
          return leaves(rhs) if rhs
        end
        [node]
      else
        [node]
      end
    end
  end
end
