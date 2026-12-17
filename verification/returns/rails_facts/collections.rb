# frozen_string_literal: true

module RailsFacts
  class Collections
    def initialize(db,disabled,signatures)
      @db, @disabled, @signatures = db,disabled,signatures
      lock = File.join(db.root,"Gemfile.lock")
      @lock = File.read(lock) if File.file?(lock)
    end

    def package(name)
      return unless @lock
      versions = @lock.scan(/^    #{Regexp.escape(name)} \(([0-9.]+)(?:-[^)]*)?\)$/).flatten.uniq
      return unless versions.one?
      {gem:name,version:versions.first,lock_sha:Digest::SHA256.hexdigest(@lock)}
    end

    def json_sum(node,owner)
      return if @disabled.include?("json_sum") || node.block || node.safe_navigation?
      args = node.arguments&.arguments
      return unless args&.one? && Prism::FloatNode === args.first
      values = node.receiver
      return unless Prism::CallNode === values && values.name == :values && !values.block &&
        !values.arguments && !values.safe_navigation?
      field = values.receiver
      return unless Prism::CallNode === field && !field.arguments && !field.block &&
        (!field.receiver || Prism::SelfNode === field.receiver)
      key = [owner,field.name.to_s]
      return unless @signatures[key] == "#{JsonValues::NAME}?"
      scope = @db.contexts[node].grep(Prism::DefNode).min_by { _1.location.length }
      return unless scope && !scope.receiver
      # Of the recursive JSON alternatives only Hash has values. Non-numeric
      # JSON scalars and containers cannot be added to a Float on normal exit.
      {type:"::Float",rule:"json_sum",reader:key,initial:args.first.slice,
       deps:["json_value","json_sum",key.join(".")],
       assumes:"standard Hash#values and Array#sum, JSON primitives without custom coercion",
       exceptions:["non-Hash receiver","non-numeric element"]}
    end

    def infer(node,owner)
      return json_sum(node,owner) if node.name == :sum
      return unless node.name == :count && !node.block && !node.arguments && !node.safe_navigation?
      recv = node.receiver
      return unless Prism::CallNode === recv && !recv.block && !recv.arguments && !recv.safe_navigation?
      fn = @db.contexts[node].grep(Prism::DefNode).min_by { _1.location.length }
      return unless fn
      nodes = [fn]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      if recv.name == :uniq
        expr = recv.receiver
        return unless Prism::CallNode === expr && expr.name == :map && Prism::BlockArgumentNode === expr.block &&
          Prism::SymbolNode === expr.block.expression && Prism::LocalVariableReadNode === expr.receiver
        outer = @db.contexts[node].grep(Prism::BlockNode).min_by { _1.location.length }
        return unless outer && Prism::BlockParametersNode === outer.parameters
        params = outer.parameters.parameters&.requireds
        return unless params&.one? && Prism::RequiredParameterNode === params.first && params.first.name == expr.receiver.name
        return unless @db.single_binding(nodes,outer,expr.receiver.name).empty?
        transform = nodes.grep(Prism::CallNode).find { _1.block == outer }
        return unless transform&.name == :transform_values
        group = transform.receiver
        return unless Prism::CallNode === group && group.name == :group_by && group.block
        rule = "group_arrays"
        witness = transform.slice
        assumes = "standard Enumerable#group_by, Hash#transform_values, Array#map and uniq"
      else
        local = recv.receiver
        return unless Prism::LocalVariableReadNode === local && local.depth.zero?
        writes = @db.single_binding(nodes,fn,local.name)
        if recv.name == :children
          lib = package("nokogiri") or return
          return unless writes.any? && writes.all? do |w|
            Prism::LocalVariableWriteNode === w && Prism::CallNode === w.value &&
              w.value.receiver&.slice == "Nokogiri::HTML5" && w.value.name == :fragment && !w.value.block
          end
          return unless Prism::StatementsNode === fn.body && fn.body.body.any? { writes.include?(_1) && _1.location.end_offset < node.location.start_offset }
          witness = writes.map(&:slice)
          rule = "fragment_children"
          assumes = "Nokogiri HTML5 fragment and NodeSet children with Enumerable#count"
        elsif recv.name == :errors
          lib = package("activemodel") or return
          return unless writes.empty? && fn.parameters&.requireds&.any? { Prism::RequiredParameterNode === _1 && _1.name == local.name }
          ops = nodes.grep(Prism::CallNode).select { _1.receiver&.slice == recv.slice }.map(&:name)
          return unless ops.include?(:full_messages)
          witness = ops
          rule = "model_errors"
          assumes = "input uses ActiveModel::Validations and standard ActiveModel::Errors, not an arbitrary duck type"
        else
          return
        end
      end
      return if @disabled.include?(rule)
      {type:"::Integer",rule:,witness:,assumes:,lib:}
    end
  end
end
