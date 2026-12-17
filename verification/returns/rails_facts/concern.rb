# frozen_string_literal: true

module RailsFacts
  class Concern
    attr_reader :generated

    def initialize(job)
      @job, @db, @query = job, job.db, job.query
      @generated, @hosts = [], {}
    end

    def collect
      @db.models.each do |host, model|
        body = model[:body].grep(Prism::CallNode)
        body.each do |call|
          next unless call.name == :include && !call.receiver && call.arguments
          call.arguments.arguments.each do |arg|
            next unless @db.concerns.key?(arg.slice)
            (@hosts[arg.slice] ||= []) << host
          end
        end
        model[:macros].each do |_,call,_,options|
          next unless call.name == :enum && !(options.keys & %w[prefix suffix scopes]).any?
          values = call.arguments.arguments[1]
          next unless Prism::CallNode === values && values.name == :index_by && values.block&.slice == "&:itself"
          next unless Prism::ArrayNode === values.receiver
          values.receiver.elements.each do |item|
            key = @db.literal(item)
            @query.scopes[[host,key]] = [host,[]] if key
          end
        end
      end
    end

    def evaluate
      @hosts.each do |mod, hosts|
        path,calls = @db.concerns.fetch(mod)
        next unless calls.any? { |c| c.name == :extend && c.arguments&.slice == "ActiveSupport::Concern" }
        blocks = calls.select { |c| Prism::BlockNode === c.block && !c.receiver && Prism::StatementsNode === c.block.body }
        scopes = blocks.select { _1.name == :included }.flat_map { _1.block.body.body }.grep(Prism::CallNode).select { _1.name == :scope }
        macros = blocks.select { _1.name == :class_methods }.flat_map { _1.block.body.body }.grep(Prism::DefNode)
        hosts.each do |host|
          @query.learn(scopes.filter_map do |call|
            key,lambda = call.arguments.arguments
            [host,@db.literal(key),lambda] if Prism::LambdaNode === lambda
          end)
          macros.each { |macro| install(path,mod,host,macro) }
        end
        common = @generated.select { _1[:module] == mod }.group_by { _1[:name] }
        common.each do |name, entries|
          next unless entries.map { _1[:host] }.sort == hosts.sort && entries.map { _1[:state] }.uniq.one?
          @job.edges[[mod,name]] = entries.first[:state]
        end
      end
    end

    def install(path,mod,host,macro)
      return unless macro.parameters && Prism::StatementsNode === macro.body
      model = @db.models.fetch(host)
      calls = model[:body].grep(Prism::CallNode).select { !_1.receiver && _1.name == macro.name }
      return unless calls.one? && calls.first.arguments
      call = calls.first
      bindings = @db.options(call)
      macro.parameters.requireds.zip(call.arguments.arguments).each { |p,a| bindings[p.name.to_s] = @db.literal(a) }
      return unless bindings.values.all? { String === _1 && /\A\w+\z/.match?(_1) }
      private_names = macro.body.body.grep(Prism::CallNode).select { _1.name == :private }.flat_map do |call|
        (call.arguments&.arguments || []).map { @db.literal(_1) }
      end
      macro.body.body.grep(Prism::CallNode).each do |define|
        next unless define.name == :define_method && !define.receiver && Prism::BlockNode === define.block &&
          !define.block.parameters && define.block.body&.body&.one?
        name = @db.literal(define.arguments.arguments.first)
        next unless name && !model[:defs].include?(name)
        expr = define.block.body.body.first
        chain = []
        while Prism::CallNode === expr && !expr.block
          selector = expr.name.to_s
          if %i[send public_send].include?(expr.name)
            arg = expr.arguments&.arguments
            break unless arg&.one? && Prism::LocalVariableReadNode === arg.first
            selector = bindings[arg.first.name.to_s] or break
          end
          chain.unshift(selector)
          expr = expr.receiver
        end
        next if expr || chain.empty?
        state = [host,nil]
        chain.each do |selector|
          receiver, keys = state
          if keys
            step = @query.scopes[[receiver,selector]]
            next if Query::KEEP.include?(selector.to_sym)
            state = step && [receiver,(keys+step.last).uniq]
          else
            type = @job.signatures[[receiver,selector]]
            state = @job.edges[[receiver,selector]] || (type && [type.delete_prefix("::").delete_suffix("?"),nil])
          end
          break unless state
        end
        next unless state && @db.models.key?(state.first)
        type = "::#{state.first}" + (state.last ? "::ActiveRecord_Relation" : "?")
        @generated << {module: mod,host:,name:,private: private_names.include?(name),state:,bindings:,chain:,type:,verified: false,
                       definition: @db.site(path,define), invocation: @db.site(model[:site][:path],call)}
        @job.edges[[host,name]] = state
      end
    end
  end
end
