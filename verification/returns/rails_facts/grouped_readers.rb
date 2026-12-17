# frozen_string_literal: true

module RailsFacts
  # An Enumerable group_by on a query yields arrays of records. The
  # method named count on one such record may be a registered attribute.
  class GroupedReaders
    def initialize(job,disabled)
      @exports = {}
      @job, @db, @boot, @disabled = job,job.db,job.boot,disabled
    end

    def infer(node,owner)
      return unless node.name == :count && !node.arguments && !node.block &&
        Prism::LocalVariableReadNode === node.receiver && node.receiver.depth.zero?
      context = @db.contexts[node]
      block = context.grep(Prism::BlockNode).min_by { _1.location.length }
      return unless block && Prism::BlockParametersNode === block.parameters
      params = block.parameters.parameters&.requireds
      return unless params&.one? && Prism::RequiredParameterNode === params.first && params.first.name == node.receiver.name
      return unless Prism::StatementsNode === block.body
      nodes = [block.body]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      return unless @db.single_binding(nodes,block,node.receiver.name).empty?
      mapper = context.grep(Prism::CallNode).find { _1.block == block }
      return unless mapper&.name == :map && Prism::ParenthesesNode === mapper.receiver
      body = mapper.receiver.body
      return unless Prism::StatementsNode === body && body.body.one?
      fallback = body.body.first
      return unless Prism::OrNode === fallback && Prism::ArrayNode === fallback.right && fallback.right.elements.empty?
      reader = fallback.left
      return unless Prism::CallNode === reader && !reader.receiver && !reader.arguments && !reader.block
      name = reader.name.to_s
      source = @db.models.dig(owner,:site) or return
      methods = @boot.dig(owner,"methods") or return
      decl = @db.models[owner][:body].grep(Prism::CallNode).find do |c|
        c.name == :attr_accessor && !c.receiver && c.arguments&.arguments&.any? { @db.literal(_1) == name }
      end
      return unless decl && [name,"#{name}="].all? do |key|
        m = methods[key]
        m && m["original"] == key && m["sha"] == source[:sha] && m["line"] == decl.location.start_line
      end
      writes = @db.writes.fetch("#{name}=",[])
      return if writes.empty? || @db.writes.key?("@#{name}")
      witnesses = []
      writes.each do |site,value|
        return unless Prism::CallNode === value && value.name == :[] && value.arguments&.arguments&.one?
        input = value.receiver
        sources = if Prism::InstanceVariableReadNode === input
                    @db.writes.fetch(input.name.to_s,[])
                  else
                    [[site,input]]
                  end
        return if sources.empty?
        sources.each do |where,expr|
          next if Prism::HashNode === expr && expr.elements.empty?
          info = factory(expr) or return
          witnesses << info.merge(write:site,origin:where)
        end
      end
      targets = witnesses.map { _1[:model] }.uniq
      return unless targets.one?
      target = targets.first
      type = @job.signatures[[target,"count"]] or return
      runtime = @boot.dig(target,"methods","count")
      return unless runtime && runtime["attribute"]
      deps = ["grouped_reader","#{owner}.#{name}","#{target}.count"]
      return unless (@disabled & deps).empty?
      result = {rule: :grouped_reader,type:,target:,runtime:,deps:,witnesses:,reader:methods[name],
       assumes:"only observed accessor and ivar writes, no mutation of grouped arrays, stable map block parameter and normal group_by"}
      @exports[[owner,name]] = {owner:,name:,type:"::Array[::#{target}]?",verified:false,proof:result}
      fn = context.grep(Prism::DefNode).min_by { _1.location.length }
      if fn && !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
        tail = fn.body.body.first
        observed = methods[fn.name.to_s]
        if Prism::CallNode === tail && tail.receiver == mapper && tail.name == :join && !tail.block &&
            block.body.body.one? && Prism::InterpolatedStringNode === block.body.body.first &&
            observed && observed["sha"] == source[:sha] && observed["line"] == fn.location.start_line &&
            observed["original"] == fn.name.to_s && nodes.none? { %i[break_node next_node return_node].include?(_1.type) }
          @exports[[owner,fn.name]] = {owner:,name:fn.name,type:"::String",verified:false,proof:result,
                                        runtime:observed,assumes:"standard Array#map and Array#join on normal return"}
        end
      end
      result
    end

    def write(dest)
      rows = @exports.values
      text = rows.group_by { _1[:owner] }.map do |owner, entries|
        body = entries.map { |r| "  def #{r[:name]}: () -> #{r[:type]}" }
        "class ::#{owner}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/grouped_readers.rbs",text)
      File.write("#{dest}/grouped_readers.json",JSON.pretty_generate(rows))
    end

    def factory(expr)
      return unless Prism::CallNode === expr && Prism::ConstantReadNode === expr.receiver
      model = expr.receiver.name.to_s
      m = @db.models[model] or return
      fn = m[:body].grep(Prism::DefNode).find { Prism::SelfNode === _1.receiver && _1.name == expr.name }
      return unless fn && Prism::StatementsNode === fn.body && fn.body.body.one?
      runtime = @boot.dig(model,"methods","self.#{fn.name}")
      return unless runtime && runtime["line"] == fn.location.start_line && runtime["sha"] == m[:site][:sha]
      group = fn.body.body.first
      return unless Prism::CallNode === group && group.name == :group_by && Prism::BlockArgumentNode === group.block &&
        Prism::SymbolNode === group.block.expression
      state = @job.query.resolve(group.receiver,model,{},true)
      return unless state && state.first == model && state.last
      {model:,factory:fn.name,runtime:,keys:state.last}
    end
  end
end
