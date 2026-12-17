# frozen_string_literal: true

module RailsFacts
  # Specialize a member operation at one factory call. No constraint on
  # other instances of the same Data class follows from this proof.
  class ProductUse
    def initialize(db,boot,disabled)
      @db, @boot, @disabled = db,boot,disabled
      @products = Products.emit(db,disabled).select { _1[:rbs] }
    end

    def one(block)
      return unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
      block.body.body.first
    end

    def mapped_array?(expr,body)
      return true if Prism::ArrayNode === expr
      return unless Prism::CallNode === expr && expr.name == :fetch && !expr.block &&
        Prism::LocalVariableReadNode === expr.receiver && expr.arguments&.arguments&.size == 2 &&
        Prism::ArrayNode === expr.arguments.arguments.last
      defs = body.grep(Prism::LocalVariableWriteNode).select { _1.name == expr.receiver.name }
      return unless defs.one?
      transform = defs.first.value
      return unless Prism::CallNode === transform && transform.name == :transform_values
      group = transform.receiver
      return unless Prism::CallNode === group && group.name == :group_by && group.block
      projection = one(transform.block)
      return unless Prism::BlockNode === transform.block && Prism::BlockParametersNode === transform.block.parameters
      args = transform.block.parameters.parameters&.requireds
      return unless args&.one? && Prism::RequiredParameterNode === args.first && Prism::CallNode === projection && projection.name == :map &&
        Prism::LocalVariableReadNode === projection.receiver && projection.receiver.name == args.first.name &&
        Prism::BlockArgumentNode === projection.block && Prism::SymbolNode === projection.block.expression
      defs.first.slice
    end

    def infer(node)
      return unless node.name == :count && !node.block && !node.arguments &&
        Prism::LocalVariableReadNode === node.receiver && node.receiver.depth.zero?
      context = @db.contexts[node]
      block = context.grep(Prism::BlockNode).min_by { _1.location.length }
      return unless block&.body && Prism::BlockParametersNode === block.parameters
      params = block.parameters.parameters
      return unless params&.requireds&.one? && Prism::RequiredParameterNode === params.requireds.first && params.requireds.first.name == node.receiver.name
      return unless @db.single_binding([block.body,*descendants(block.body)],block,node.receiver.name).empty?
      mapper = context.grep(Prism::CallNode).find { _1.block == block }
      return unless mapper&.name == :map && Prism::CallNode === mapper.receiver
      factory = mapper.receiver
      owner = factory.receiver&.slice
      model = @db.models[owner] or return
      defs = model[:body].grep(Prism::DefNode).select { Prism::SelfNode === _1.receiver && _1.name == factory.name }
      return unless defs.one?
      fn = defs.first
      runtime = @boot.dig(owner,"methods","self.#{fn.name}")
      return unless runtime && runtime["sha"] == model[:site][:sha] && runtime["line"] == fn.location.start_line
      body = fn.body
      body = body.statements if Prism::BeginNode === body && !body.rescue_clause && !body.else_clause
      return unless Prism::StatementsNode === body && !descendants(fn).any? { %i[return_node break_node next_node].include?(_1.type) }
      tail = body.body.last
      return unless Prism::CallNode === tail && tail.name == :map
      ctor = one(tail.block)
      return unless Prism::CallNode === ctor && ctor.name == :new && Prism::ConstantReadNode === ctor.receiver
      name = "#{owner}::#{ctor.receiver.name}"
      product = @products.find { _1[:owner] == name } or return
      data = @db.data.find { _1[1] == name }.last
      return unless data.block
      methods = data.block.body.body.select { _1.name == node.name }
      return unless methods.one? && !methods.first.parameters
      return unless Prism::StatementsNode === methods.first.body
      size = methods.first.body.body.first
      return unless methods.first.body.body.one? && Prism::CallNode === size && size.name == :size && !size.arguments &&
        Prism::CallNode === size.receiver && !size.receiver.receiver && !size.receiver.arguments
      index = product[:fields].index(size.receiver.name.to_s)
      return unless index && ctor.arguments&.arguments&.size == product[:fields].size
      argument = ctor.arguments.arguments[index]
      proof = mapped_array?(argument,body.body) or return
      deps = product[:deps] + ["product_use","#{owner}.#{fn.name}"]
      return unless (@disabled & deps).empty?
      {rule: :product_use,type: "::Integer",deps:,runtime:,site: product[:site], member: size.slice,
       argument: argument.slice, proof:, assumes: "standard map, group_by and Array#size, no hidden writes or product overrides"}
    end

    def descendants(node)
      nodes = node.compact_child_nodes
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end
  end
end
