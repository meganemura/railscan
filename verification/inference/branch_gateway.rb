# frozen_string_literal: true
# A join of *all* syntactic branch results. A missing else contributes nil.
module BranchGateway
  def branch_join(body)
    return unless body && simple_gateway?(body)
    tail = body.type == :begin ? body.children.last : body
    return unless tail&.type == :if || (ENV["EXIT_SPLIT"] == "1" && tail&.type == :send && tail.children.last.respond_to?(:type) && tail.children.last.type == :kwargs)
    pending = [tail]
    answers = []
    until pending.empty?
      node = pending.shift
      node = node.children.last while node&.type == :begin
      case node&.type
      when :if
        pending.concat(node.children.drop(1))
      when nil,:nil
        answers << {result:"nil"}
      when :true,:false
        answers << {result:"bool"}
      when :send
        proof = yield(node) or return
        answers << proof
      else
        return
      end
    end
    return unless answers.any? { _1[:coverage] }
    normal = answers.reject { _1[:exception] }
    return if normal.empty?
    {source:Digest::SHA256.hexdigest(body.loc.expression.source),arms:answers,
     result:normal.map { _1.fetch(:result) }.uniq.sort.join(" | "),
     assumes:"Complete boot dispatch on every normal branch. Explicit returns remain separately checked."}
  end

  # A keyword bundle is one positional Hash only for a Ruby rest method
  # with no keyword parameters. Check every observed receiver.
  def keyword_join(leaf,table,host)
    params = Thread.current[:gateway_parameters] or return
    recv,name,*args = leaf.children
    return if recv || args.empty? || args.last.type != :kwargs
    return if args.size > 1 && ENV["REST_PREFIX"] != "1"
    return if args[0...-1].any? { %i[splat kwargs block_pass forwarded_args].include?(_1.type) }
    keys = args.last.children.map do |pair|
      return unless pair.type == :pair && pair.children.first.type == :sym
      pair.children.first.children.first.to_s
    end
    return unless keys.any? && keys.uniq == keys
    owner = GatewayBoot.direct(table,name) or return
    cover = table.coverage.check(host,name,owner) or return
    observed = cover[:observed] or return
    return unless observed.keys.all? { |klass| params.dig(klass,name.to_s) == ["rest"] }
    return unless GatewayAxioms.compatible?(owner,name,args)
    cover = cover.merge(axioms:table.axioms.fetch([owner,name],[])) if table.axioms
    sig = table.fetch([owner,name])
    method = RBS::Parser.parse_method_type(sig)
    return unless method.type.rest_positionals && method.type.optional_keywords.empty? && !method.type.rest_keywords
    result = GatewayBoot.positional_result(method,args.size) or return
    part = yield(owner,name,keys,result,sig,args.size) or return
    part.merge(coverage:cover,source:Digest::SHA256.hexdigest(leaf.loc.expression.source),result:,
      keywords:{keys:,positionals:args.size-1,parameters:["rest"],assumes:"Ruby positional hash conversion on every receiver"})
  end

  def exception_arm(leaf,table,host)
    return unless ENV["EXIT_SPLIT"] == "1" && leaf.children.size == 3 && leaf.children.take(2) == [nil,:raise]
    return unless leaf.children.last.type == :const
    coverage = table.coverage.check(host,:raise,"::Kernel")
    return unless coverage && coverage[:observed] && yield
    {exception:"::Kernel#raise",result:"bot",coverage:,source:Digest::SHA256.hexdigest(leaf.loc.expression.source),
     assumes:"Unmodified Kernel raise and no local rescue"}
  end

  def scarp_proof(body,calls,table,host)
    super || branch_join(body) do |leaf|
      abrupt = exception_arm(leaf,table,host) do
        hits = calls[[range_of(leaf),"raise"]]
        hits&.one? && hits.first.values_at("kind","receiver_type","method_decls","return_type") == ["typed","self",["::Kernel#raise"],"bot"]
      end
      next abrupt if abrupt
      super(leaf,calls,table,host) || keyword_join(leaf,table,host) do |owner,name,keys,result,sig,count|
        entries = calls[[range_of(leaf),name.to_s]]
        next unless entries&.one?
        entry = entries.first
        target = "#{owner}##{name}"
        next unless entry["kind"] == "typed" && entry["receiver_type"] == "self" && entry["method_decls"] == [target]
        next unless entry["return_type"] == result && entry.fetch("arguments").size == count-1 && entry["keyword_splats"] == []
        next unless entry.fetch("keywords").keys.sort == keys.sort
        {dispatch:[[target,sig,result]]}
      end
    end
  end

  def body_type(node,typing,parents)
    raw = super
    return raw unless Thread.current[:gateway_table] && raw == "untyped"
    proof = steep_join(node,node,typing)
    return raw unless proof
    File.open(Thread.current[:gateway_log],"a") { _1.puts JSON.generate(proof.merge(boot:Thread.current[:gateway_boot])) }
    proof.fetch(:result)
  end

  def steep_join(expression,node,typing)
    branch_join(expression) do |leaf|
      part = gateway_proof(leaf,typing,enclosing:node)
      next part.merge(result:part.fetch(:declarations).last.last) if part
      hosts = typing.source_index.method_index.filter_map do |method,entry|
        method.type_name.to_s if Steep::InstanceMethodName === method && entry.definitions.any? { |n| n.type == :def && n.children.last.equal?(node) }
      end
      next unless hosts.one?
      abrupt = exception_arm(leaf,Thread.current[:gateway_table],hosts.first) do
        call = typing.call_of(node:leaf)
        call.respond_to?(:method_decls) && call.method_decls.map { _1.method_name.to_s }.uniq == ["::Kernel#raise"] && type_of(leaf,typing) == "bot"
      end
      next abrupt if abrupt
      keyword_join(leaf,Thread.current[:gateway_table],hosts.first) do |owner,_,_,_,_,count|
        declaration = gateway_contract(leaf,typing,owner,count)
        {declarations:[declaration]} if declaration
      end
    end
  end
end
