# Conditional semantics for a sealed, single-class forwarding fragment.
# Construction and analysis consume source only. Never evaluate input.
require "prism"
require "digest"
require "json"

module Flow
  class Unknown < StandardError; end
  class Program
    def initialize(text)
      @sha = Digest::SHA256.hexdigest(text)
      parsed = Prism.parse(text)
      top = classes(parsed.value.statements.body)
      raise Unknown, "class" unless parsed.success? && top.one? && Prism::ClassNode === top.first
      klass = top.first
      raise Unknown, "inheritance" unless !klass.superclass && Prism::ConstantReadNode === klass.constant_path
      @owner = klass.constant_path.name.to_s
      entry, visibility, *rest = klass.body&.body
      raise Unknown, "entry" unless Prism::DefNode === entry && entry.name == :start &&
        Prism::CallNode === visibility && visibility.slice == "private" && !rest.empty?
      @formals = {}
      @defs = {}
      [entry, *rest].each do |d|
        raise Unknown, "definition" unless Prism::DefNode === d && !d.receiver && !@defs.key?(d.name)
        params = d.parameters&.compact_child_nodes || []
        raise Unknown, "parameters" unless params.all? { Prism::RequiredParameterNode === _1 }
        names = params.map(&:name)
        raise Unknown, "duplicate" unless names.uniq == names
        @formals[d.name] = names
        @defs[d.name] = d
      end
      @sites = {}
      @code = @defs.transform_values { |d| statements(d.body, @formals.fetch(d.name)) }
    end

    def classes(nodes) = nodes

    def atom(n, params)
      case n
      when Prism::LocalVariableReadNode
        params.index(n.name) or raise Unknown, "unbound"
      when Prism::IntegerNode then "::Integer"
      when Prism::StringNode then "::String"
      when Prism::TrueNode then "::TrueClass"
      when Prism::FalseNode then "::FalseClass"
      when Prism::NilNode then "::NilClass"
      else raise Unknown, "atom"
      end
    end

    def statements(body, params)
      return [] unless body
      raise Unknown, "statements" unless Prism::StatementsNode === body
      body.body.flat_map { |n| instruction(n, params) }
    end

    def instruction(n, params)
      case n
      when Prism::ParenthesesNode then statements(n.body, params)
      when Prism::CallNode
        name = n.name
        args = n.arguments&.arguments || []
        raise Unknown, "dispatch" unless !n.receiver && !n.block && !n.safe_navigation? &&
          @formals.fetch(name, nil)&.size == args.size
        pos = n.location.start_offset
        @sites[pos] = [name, n.location.end_offset]
        [[:call, pos, name, args.map { atom(_1, params) }]]
      when Prism::IfNode, Prism::UnlessNode
        other = Prism::IfNode === n ? n.subsequent : n.else_clause
        raise Unknown, "elsif" if other && !(Prism::ElseNode === other)
        yes = statements(n.statements, params)
        no = statements(other&.statements, params)
        yes, no = no, yes if Prism::UnlessNode === n
        [[:guard, n.predicate.location.start_offset, atom(n.predicate, params), yes, no]]
      else
        atom(n, params)
        []
      end
    end

    def sites_in(code)
      code.flat_map do |op, pos, _, left, right|
        op == :call ? [pos] : sites_in(left) + sites_in(right)
      end
    end

    def select(code, values, guards)
      code.flat_map do |op, pos, arg, left, right|
        if op == :guard || op == :non_nil
          val = Integer === arg ? values.fetch(arg) : arg
          pass = !["::FalseClass", "::NilClass", "falsey"].include?(val)
          if op == :non_nil
            raise Unknown, "unsplit nil" if val == "falsey"
            pass = val != "::NilClass"
          end
          test = [pos, val, pass, sites_in(pass ? right : left)]
          test << op if op == :non_nil
          guards << test
          select(pass ? left : right, values, guards)
        else
          [[pos, arg, left.map { Integer === _1 ? values.fetch(_1) : _1 }, left.first == 0]]
        end
      end
    end

    def partitions = %w[falsey truthy]

    # Ground the input partitions at the entry. Keep the entire tuple at
    # each call. Only selected calls generate frames, even in a cycle.
    def analyze
      count = @formals.fetch(:start).size
      raise Unknown, "entry budget" if count > 8
      frames = []
      index = {}
      intern = lambda do |key|
        index[key] ||= begin
          raise Unknown, "frame budget" if frames.size >= 1024
          frames << key
          frames.size - 1
        end
      end
      rules = []
      partitions.repeated_permutation(count) do |values|
        rules << [2 * intern.call([:start, values]), []]
      end
      edges = []
      tests = []
      frames.each_with_index do |(name, values), i|
        guards = []
        prior = [2 * i]
        select(@code.fetch(name), values, guards).each do |pos, target, args, copy|
          child = intern.call([target, args])
          rules << [2 * child, prior.dup]
          edges << [i, pos, child, copy, rules.size - 1]
          prior << 2 * child + 1
        end
        tests << guards
        rules << [2 * i + 1, prior]
      end
      ranks = Flow.solve(rules)
      active, blocked = edges.partition { |e| rules[e.last].last.all? { ranks.key?(_1) } }
      live = frames.each_index.select { ranks.key?(2 * _1) }
      types = {}
      live.each do |i|
        name, args = frames[i]
        next if name == :start
        (types[name] ||= []) << args.first
      end
      types.transform_values! { _1.uniq }
      unknown = types.values.flatten.any? { !_1.to_s.start_with?("::") }
      {sha256: @sha, owner: @owner, entry: :start, sites: @sites, frames:, tests:, rules:,
       ranks:, active:, blocked:, live:, absent_sites: @sites.keys - active.map { _1[1] },
       conditional_types: unknown ? nil : types, production: false,
       open_obligations: %w[only_start stable_self_lookup no_external_effects
                            unchanged_lexical_context exact_source normal_resources]}
    end
  end

  # Least model. Fact 2*i means entry, 2*i+1 means finite normal completion.
  def self.solve(rules)
    ranks = {}
    loop do
      size = ranks.size
      rules.each do |head, needs|
        next if ranks.key?(head) || !needs.all? { ranks.key?(_1) }
        ranks[head] = 1 + (needs.map { ranks.fetch(_1) }.max || -1)
      end
      return ranks if ranks.size == size
    end
  end
end
