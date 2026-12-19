# frozen_string_literal: true
require_relative "selector_flow"

# Counterfactual only: require a complete caller set for the selected
# helper in addition to the ordinary Ruby binding and lookup assumptions.
module SelectorReplay
  module_function
  def candidates(texts)
    root = Digest::SHA256.hexdigest(JSON.generate(texts.sort))
    texts.flat_map do |path,src|
      next [] unless src.include?("define_method")
      nodes = [Prism.parse(src).value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::DefNode).filter_map do |fn|
        next unless Prism::StatementsNode === fn.body
        call = fn.body.body.first
        next unless Prism::CallNode === call && call.name == :define_method &&
          Prism::LocalVariableReadNode === call.receiver && call.arguments&.arguments&.one?
        arg = call.arguments.arguments.first
        next unless Prism::LocalVariableReadNode === arg && arg.depth.zero?
        index = fn.parameters&.requireds&.index { _1.name == arg.name } or next
        next if texts.any? { |p,t| p != path && t.include?(fn.name.to_s) }
        flow = SelectorFlow.new(src)
        digest = Digest::SHA256.hexdigest(src)
        proof = flow.infer(fn.name,index,closed_digest:digest) or next
        label = "define_method at #{path}:#{call.location.start_line}"
        proof.merge(root:,label:,helper:fn.name,slot:index,requires:"all helper invocations covered including reflection")
      end
    end
  end

  module Overlay
    def initialize(texts,hierarchy)
      super
      @assumptions = []
      SelectorReplay.candidates(texts).each do |proof|
        next unless ENV["ASSUME_CLOSED"] == proof[:root]
        # Only replace a unique cause. A second wildcard remains blocking.
        next unless @names[["*",nil]] == proof[:label]
        @assumptions << proof
        @names.delete(["*",nil])
        @patterns["*"] ||= []
      end
    end
    def matching(host,name)
      if host == "*"
        proof = @assumptions.find { SelectorFlow.possible?(_1,name) }
        return proof[:label] if proof
      end
      super
    end
  end
end
