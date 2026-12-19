# frozen_string_literal: true
# Conditional probe on Steep's body result. Keep each return and the
# checker's diagnostics; check a total signature independently of arguments.
require "digest"
require_relative "gateway_boot"
module ExitGateway
  FORBIDDEN = %i[block numblock itblock rescue ensure retry redo break next
                 yield super zsuper def defs class module sclass].freeze
  def simple_gateway?(node)
    return true unless Parser::AST::Node === node
    !FORBIDDEN.include?(node.type) && node.children.all? { simple_gateway?(_1) }
  end

  def gateway_contract(node, typing, owner, count)
    call = typing.call_of(node: node)
    return unless call.respond_to?(:method_decls)
    decls = call.method_decls.to_a
    return unless decls.one?
    name = decls.first.method_name
    return unless Steep::InstanceMethodName === name && name.method_name == node.children[1]
    return unless name.type_name.to_s == owner
    methods = method_types_of(name)
    return unless methods && !methods.empty?
    if (table = Thread.current[:gateway_table])
      return unless GatewayBoot.matches?(table,owner,name.method_name,methods)
    end
    answers = methods.map { GatewayBoot.positional_result(_1,count) }.uniq
    return unless answers.one? && answers.first && answers.first.match?(/\A(?:::[A-Z]\w*)+\z/) && answers.first == type_of(node, typing)
    [name.to_s, methods.map(&:to_s).sort, answers.first]
  end

  def gateway_proof(body, typing, enclosing: body)
    return unless %i[begin send].include?(body.type) && simple_gateway?(body)
    tail = body.type == :begin ? body.children.last : body
    return unless tail.type == :send
    getter, selector, *args = tail.children
    return unless selector.to_s.match?(/\A[a-z_]\w*[!?]?\z/) && !args.empty?
    return if args.any? { %i[splat kwargs block_pass forwarded_args].include?(_1.type) }
    if getter
      return unless getter.type == :send && getter.children.size == 2 && !getter.children.first
      premise = Thread.current[:gateway_owners]&.fetch(getter.children[1], nil) or return
      first = gateway_contract(getter, typing, premise, 0) or return
      owner = first.last
    else
      owner = GatewayBoot.direct(Thread.current[:gateway_table],selector) or return
    end
    return unless GatewayAxioms.compatible?(owner,selector,args)
    last = gateway_contract(tail, typing, owner, args.size) or return
    return unless last.last == type_of(body, typing)
    if (table = Thread.current[:gateway_table])
      return if getter && table.coverage.direct_only?(owner,selector)
      hosts = typing.source_index.method_index.filter_map do |method,entry|
        method.type_name.to_s if Steep::InstanceMethodName === method && entry.definitions.any? { |n| n.type == :def && n.children.last.equal?(enclosing) }
      end
      return unless hosts.one?
      cover = table.coverage.check(hosts.first,getter ? getter.children[1] : selector,premise || owner) or return
      cover = cover.merge(axioms:table.axioms.fetch([owner,selector],[])) if table.axioms
    end
    { conditional: true, coverage: cover, start: body.loc.expression.begin_pos, declarations: [first,last].compact,
      source: Digest::SHA256.hexdigest(body.loc.expression.source),
      assumes: "Complete boot dispatch for getter and receiver; no overriding, mutation of dispatch or nonlocal exits. Normal results only." }
  end

  def body_type(node, typing, parents)
    return super unless Thread.current[:gateway_owners] && node
    previous = @gateway_body
    begin
      @gateway_body = node
      super
    ensure
      @gateway_body = previous
    end
  end

  def overload_by_untyped?(node, typing, block: false)
    hold = super
    return hold unless hold && !block && node && node.equal?(@gateway_body)
    proof = gateway_proof(node, typing)
    return hold unless proof
    (Thread.current[:gateways] ||= []) << proof
    if (path = Thread.current[:gateway_log])
      File.open(path,"a") { _1.puts JSON.generate(proof.merge(boot: Thread.current[:gateway_boot])) }
    end
    false
  end
end
