# frozen_string_literal: true

require_relative "scope_branches"
module CountScopeGraph
  module_function

  def index(root)
    sites = Hash.new { |h,k| h[k] = [] }
    Dir["#{root}/app/models/**/*.rb"].sort.each do |path|
      file = File.binread(path)
      ast = Prism.parse(file)
      raise path unless ast.success?
      ast.value.statements.body.grep(Prism::ClassNode).each do |cls|
        next unless Prism::StatementsNode === cls.body
        cls.body.body.grep(Prism::CallNode).each do |call|
          next unless call.name == :scope && !call.receiver && !call.block && call.arguments&.arguments&.size == 2
          key,lambda = call.arguments.arguments
          next unless Prism::SymbolNode === key && Prism::LambdaNode === lambda &&
            Prism::StatementsNode === lambda.body && lambda.body.body.one?
          formal = nil
          if lambda.parameters
            ps = lambda.parameters.parameters
            next unless ENV["COUNT_BRANCHES"] == "1" && ps && ps.requireds.one? && ps.compact_child_nodes == ps.requireds &&
              Prism::RequiredParameterNode === ps.requireds.first && lambda.parameters.locals.empty?
            formal = ps.requireds.first.name
          end
          sites[[cls.constant_path.slice,key.unescaped]] << [lambda.body.body.first,
            [path.delete_prefix("#{root}/"),Digest::SHA256.hexdigest(file),call.location.start_offset],formal]
        end
      end
    end
    sites
  end

  def resolve(name,scope,models,boot,stack=[],arity:0)
    key = [name,scope.to_s]
    return if stack.include?(key)
    entries = boot.fetch("entries").select { _1["name"] == name }
    return unless entries.one? && entries.first.values_at("defaults","where_owner","count_owner") ==
      [false,"ActiveRecord::Querying","ActiveRecord::Calculations"]
    candidates = models.select { _1["name"] == name }
    return unless candidates.one? && candidates.first["scopes"].include?(scope.to_s)
    model = candidates.first
    definitions = boot.fetch("scopes").fetch(key,[])
    return unless definitions.one?
    expr,site,formal = definitions.first
    return unless arity == (formal ? 1 : 0)
    if formal && Prism::IfNode === expr && ScopeBranches.plain?(expr)
      return {key:,site:,state: :plain,edges:[],steps:[:if],entry:entries.first,formal:}
    end
    calls = []
    while Prism::CallNode === expr
      return if expr.safe_navigation? || expr.block || !expr.arguments&.arguments&.one?
      calls.unshift(expr)
      expr = expr.receiver
    end
    return unless expr.nil? && calls.any?
    state = :plain
    edges = []
    calls.each do |call|
      arg = call.arguments.arguments.first
      case call.name
      when :joins,:preload
        return unless Prism::SymbolNode === arg && model["associations"].one? { _1["name"] == arg.unescaped && !_1["held"] }
      when :where
        return unless Prism::KeywordHashNode === arg && arg.elements.all? { |e| Prism::AssocNode === e &&
          Prism::SymbolNode === e.key && [Prism::IntegerNode,Prism::StringNode,Prism::TrueNode,Prism::FalseNode].any? { _1 === e.value } }
      when :group
        return unless Prism::SymbolNode === arg && model["attributes"].any? { _1["name"] == arg.unescaped }
        state = :grouped
      when :merge
        return unless call.receiver && Prism::CallNode === arg && !arg.block && !arg.safe_navigation? &&
          Prism::ConstantReadNode === arg.receiver
        args = arg.arguments&.arguments || []
        next_arg = args.first
        return unless args.empty? || (formal && args.one? && Prism::LocalVariableReadNode === next_arg && next_arg.name == formal)
        edge = resolve(arg.receiver.name.to_s,arg.name,models,boot,stack+[key],arity:args.size)
        return unless edge
        edges << edge
        state = :grouped if edge[:state] == :grouped
      else return
      end
    end
    {key:,site:,state:,edges:,steps:calls.map(&:name),entry:entries.first}
  end
end
