# frozen_string_literal: true
require "prism"
require "json"
require "open3"
require "digest"
require "fileutils"

module Actions
  module_function
  def atom(name) = {atom:{name:name}}
  def binary(op,lhs,rhs) = {binary:{op:op,lhs:lhs,rhs:rhs}}
  def formats(node, &resolve)
    block = node.block
    raise "collector" unless !node.receiver && !node.arguments && Prism::BlockNode === block
    param = /\A\|\s*([a-z_]\w*)\s*\|\z/.match(block.parameters&.slice.to_s)
    raise "format parameter" unless param && Prism::StatementsNode === block.body
    seen = []
    guards = []
    arms = block.body.body.filter_map do |arm|
      # A return during registration exits the enclosing action before
      # negotiation, even when a preceding arm would have matched.
      if Prism::IfNode === arm && !arm.subsequent && arm.statements&.body&.one?
        stop = arm.statements.body.first
        raise "conditional registration" unless Prism::ReturnNode === stop
        args = stop.arguments&.arguments || []
        raise "effectful registration" unless args.all? { |n|
          [Prism::StringNode,Prism::NilNode,Prism::TrueNode,Prism::FalseNode].include?(n.class) }
        guards << lower(arm,&resolve)
        next
      end
      raise "registration effect" unless Prism::CallNode === arm &&
        Prism::LocalVariableReadNode === arm.receiver && arm.receiver.slice == param[1] &&
        arm.call_operator == "." && [:html,:json,:xml,:js].include?(arm.name) &&
        !arm.arguments && Prism::BlockNode === arm.block && !arm.block.parameters
      raise "duplicate format" if seen.include?(arm.name)
      seen << arm.name
      lower(arm.block.body,&resolve)
    end
    raise "empty collector" if arms.empty?
    # Negotiation may fail before a handler is entered.
    body = (arms + [atom("raiseArg"),atom("raise")]).reduce { |a,b| binary("either",a,b) }
    unless guards.empty?
      guards.reverse_each { |guard| body = binary("seq",guard,body) }
      body = {scoped:{key:"registration",body:body}}
    end
    {scoped:{key:"respond_to",body:body}}
  end

  def lower(node, &resolve)
    case node
    when nil,Prism::NilNode then atom("nil")
    when Prism::StringNode then atom("string")
    when Prism::FalseNode then atom("false")
    when Prism::TrueNode then atom("true")
    when Prism::StatementsNode
      node.body.map { lower(_1,&resolve) }.reduce { |a,b| binary("seq",a,b) } || atom("nil")
    when Prism::ReturnNode
      args = node.arguments&.arguments || []
      raise "multiple return" if args.size > 1
      {returning:{body:lower(args.first,&resolve)}}
    when Prism::IfNode
      raise "condition" unless Prism::InstanceVariableReadNode === node.predicate
      raise "elsif" if node.subsequent && !(Prism::ElseNode === node.subsequent)
      binary("either",lower(node.statements,&resolve),lower(node.subsequent&.statements,&resolve))
    when Prism::AndNode,Prism::OrNode
      binary(Prism::AndNode === node ? "both" : "fallback",lower(node.left,&resolve),lower(node.right,&resolve))
    when Prism::BeginNode
      raise "else" if node.else_clause
      body = lower(node.statements,&resolve)
      if (clause = node.rescue_clause)
        raise "rescue" if clause.subsequent || clause.reference || clause.exceptions.map(&:slice) != ["ArgumentError"]
        body = binary("rescueArg",body,lower(clause.statements,&resolve))
      end
      node.ensure_clause ? binary("ensure",body,lower(node.ensure_clause.statements,&resolve)) : body
    when Prism::CallNode
      return formats(node,&resolve) if node.name == :respond_to
      if node.attribute_write? && Prism::SelfNode === node.receiver && node.call_operator == "." &&
          node.arguments&.arguments&.one? && !node.block
        return binary("write",lower(node.arguments.arguments.first,&resolve),atom("writer"))
      end
      if node.name == :[] && node.slice.match?(/\Aparams\[:[a-z_]\w*\]\z/)
        raise "open request domain" unless ENV["SCALAR_PARAMS"] == "1"
        return binary("either",atom("scalarParam"),atom("nil"))
      end
      raise "dynamic dispatch" if node.receiver || node.block
      case node.slice
      when "raise" then atom("raise")
      when "raise ArgumentError" then atom("raiseArg")
      when /\Ahead :\w+\z/, /\Arender plain: "[a-zA-Z ]*"\z/,
           /\Aredirect_(?:to|back_or_to|back fallback_location:) "\/[a-zA-Z]*"\z/
        atom(node.name.to_s)
      else
        raise "unsupported call #{node.slice}" if node.arguments || !resolve
        resolve.call(node.name)
      end
    else raise node.class.name
    end
  end

  def replay(source,out,lost)
    ast = Prism.parse_file(source)
    raise "parse" unless ast.success?
    raise "multiple top-level nodes" unless ast.value.statements.body.one?
    klass = ast.value.statements.body.fetch(0)
    raise "controller" unless Prism::ClassNode === klass && klass.superclass&.slice == "ActionController::Base"
    defs = klass.body.body.grep(Prism::DefNode)
    duplicate = defs.map(&:name).tally
    unique = defs.select { |n| !n.receiver && !n.parameters && duplicate[n.name] == 1 }.to_h { [_1.name,_1] }
    api = [:respond_to,:params,:raise,:head,:render,:redirect_to,:redirect_back,:redirect_back_or_to]
    raise "local API override" if defs.any? { api.include?(_1.name) }
    sha = Digest::SHA256.file(source).hexdigest
    rows = defs.map do |n|
      info = {name:n.name,byte:n.name_loc.start_offset,body:n.body&.slice,confirmed:false}
      begin
        raise "unsupported definition" if n.receiver || n.parameters || duplicate[n.name] != 1
        deps = []
        expand = lambda do |method,stack|
          raise "recursive helper" if stack.include?(method.name)
          lower(method.body) do |called|
            helper = unique[called]
            raise "unsupported call #{called}" unless helper
            key = "helper/#{sha}@#{helper.name_loc.start_offset}"
            deps << key
            {invoke:{key:key,body:expand.call(helper,stack+[method.name])}}
          end
        end
        ir = expand.call(n,[])
        info.merge(ir:ir,needs:deps.uniq)
      rescue RuntimeError => e
        info.merge(hold:e.message)
      end
    end
    Dir.mkdir(out)
    file = "#{out}/ir.json"
    File.write(file,JSON.generate(rows.filter_map { _1[:ir] }))
    output,status = Open3.capture2e("lean","--run",File.join(__dir__,"Exits.lean"),file,*lost)
    raise output unless status.success?
    types = JSON.parse(output.lines.last)
    raise unless types.size == rows.count { _1[:ir] }
    rows.each do |r|
      next unless r[:ir]
      t = types.shift
      r[:result] = t&.sort&.join(" | ")
      r[:hold] = "missing premise or no normal value" unless t
    end
    File.write("#{out}/evidence.json",JSON.pretty_generate({source:source,sha:sha,
      params:ENV["SCALAR_PARAMS"] == "1" ? "only absent or string keys, no other input" : "open",
      selection:"synchronous one registered format or exception; no deferred execution",
      assignment:"standard attribute assignment returns RHS on normal writer completion",
      assumptions:["stock ActionController dispatch","plain nonstreaming render","standard redirect fallback",
        "inert instance variable reads","ordinary Exception hierarchy","no overridden raise","unique helper dispatch in this controller"],lost:lost,rows:rows}))
    File.open("#{out}/members.rbs","w") do |f|
      f.puts "# Conditional fragments only. Not approved for checker installation."
      rows.each { |r| f.puts "def #{r[:name]}: () -> (#{r[:result]})" if r[:result] }
    end
    puts [rows.count { _1[:result] },rows.size].inspect
  end
end
Actions.replay(ARGV.fetch(0),ARGV.fetch(1),ARGV.drop(2)) if $PROGRAM_NAME == __FILE__
