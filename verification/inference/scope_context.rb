# frozen_string_literal: true

require "prism"
require "digest"

module Inference
  # Conditional checker context for a Rails scope extension. The module
  # names a checker view of the existing anonymous body, never a runtime
  # constant. Dispatch completeness is a separate obligation.
  module ScopeContext
    Plan = Data.define(:path, :line, :owner, :scope, :names, :signature, :digest) do
      def annotate(source)
        raise "stale scope" unless Digest::SHA256.hexdigest(source) == digest
        lines = source.lines
        lines[line - 1] = "#{lines.fetch(line - 1).chomp} # @implements #{owner}\n"
        lines.join
      end
    end
    module_function

    def plans(source, model, rbs)
      tree = Prism.parse(source)
      return [] unless tree.success?
      name = model.fetch("name")
      return [] unless name.match?(/\A[A-Z]\w*\z/)
      classes = tree.value.statements.body.select { _1.is_a?(Prism::ClassNode) && _1.constant_path.slice == name }
      return [] unless classes.one? && classes.first.body.is_a?(Prism::StatementsNode)
      calls = classes.first.body.body.select { _1.is_a?(Prism::CallNode) && _1.name == :scope }
      model.fetch("scope_extensions").filter_map do |extension|
        scope = extension.fetch("scope")
        next unless scope.match?(/\A[a-z]\w*\z/) && model.fetch("scopes").include?(scope)
        matches = calls.select do |call|
          first = call.arguments&.arguments&.first
          first.is_a?(Prism::SymbolNode) && first.unescaped == scope
        end
        next unless matches.one?
        call = matches.first
        args = call.arguments.arguments
        next unless !call.receiver && args.size == 2 && args.last.is_a?(Prism::LambdaNode)
        block = call.block
        next unless block.is_a?(Prism::BlockNode) && block.opening == "do" && !block.parameters &&
                    block.body.is_a?(Prism::StatementsNode)
        line = block.opening_loc.start_line
        next unless source.lines.fetch(line - 1).match?(/\bdo[ \t]*\r?\n\z/)
        defs = block.body.body
        next unless defs.all? { _1.is_a?(Prism::DefNode) && !_1.receiver && !_1.parameters }
        names = defs.map { _1.name.to_s }.sort
        facts = extension.fetch("defined_methods")
        next unless facts.all? { !_1.fetch("singleton") && _1.fetch("visibility") == "public" && _1.fetch("parameters").empty? }
        next unless !names.empty? && names.uniq == names && names == facts.map { _1.fetch("name") }.sort
        relation = "::#{name}::ActiveRecord_Relation"
        interface = "::#{name}::_Scope_#{scope}"
        owner = "::#{name}::InferenceScope_#{scope}"
        next unless rbs.lines.one? { _1.start_with?("class #{relation} < ") }
        next unless rbs.lines.one? { _1.start_with?("  def self.#{scope}: ") && _1.end_with?(" -> (#{relation} & #{interface})\n") }
        next if rbs.include?(owner)
        section = rbs.split("interface #{interface}\n", -1)
        next unless section.size == 2
        members = section.last.lines.take_while { _1.strip != "end" }
        next unless members.sort == names.map { "  def #{_1}: () ?{ (?) -> untyped } -> untyped\n" }.sort
        signature = "module #{owner} : #{relation}, #{interface}\n#{members.join}end\n"
        Plan.new(model.fetch("path"), line, owner, scope, names, signature, Digest::SHA256.hexdigest(source))
      end
    end
  end
end
