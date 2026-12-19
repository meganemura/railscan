# frozen_string_literal: true
# Instantiate an isolated return variable of a block-taking method.
# The proof is conditional on the core declaration and the reported
# body type holding for every element. Keep the checked calls intact.
require "rbs"
require "digest"
module MapProjection
  def block_project(types, observed, inner)
    applicable = types.select { _1.block }
    return unless applicable.one?
    m = applicable.first
    return unless m.block.required && m.type_params.one? && !m.type_params.first.upper_bound
    t = m.type_params.first.name
    f = m.type
    return unless RBS::Types::Function === f && f.required_positionals.empty? && f.required_keywords.empty?
    return if f.update(return_type:RBS::Parser.parse_type("void")).free_variables.include?(t)
    b = m.block.type
    return unless RBS::Types::Function === b && b.required_positionals.one?
    return if b.update(return_type:RBS::Parser.parse_type("void")).free_variables.include?(t)
    return unless RBS::Types::Variable === b.return_type && b.return_type.name == t
    template = f.return_type
    return unless RBS::Types::ClassInstance === template && template.free_variables.to_a == [t]
    return unless inner.match?(/\A(?:::[A-Z]\w*)+\z/)
    fill = ->(value) { template.sub(RBS::Substitution.build([t],[RBS::Parser.parse_type(value)])).to_s }
    return unless observed == fill.call("untyped")
    fill.call(inner)
  end

  def project_candidate(node, observed)
    return unless node&.type == :block
    send,args,body = node.children
    return unless send.type == :send && send.children.size == 2
    recv,selector = send.children
    return unless recv&.type == :array && recv.children.any? && recv.children.all? { _1.type == :int }
    return unless args.children.one? && %i[arg procarg0].include?(args.children.first.type) && Symbol === args.children.first.children.first
    if body&.type == :send
      receiver,_,*actuals = body.children
      return if receiver && !(receiver.type == :send && receiver.children.size == 2 && receiver.children.last == :new && receiver.children.first&.type == :const)
      return unless actuals.one? && actuals.first.type == :lvar && actuals.first.children == args.children.first.children
    elsif body&.type != :str
      return
    end
    decls,inner = yield(send,body)
    return unless decls == ["::Array##{selector}"] && inner
    builder = @map_builder ||= RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
    method = builder.build_instance(RBS::TypeName.parse("::Array")).methods[selector] or return
    types = method.defs.map(&:type)
    result = block_project(types,observed,inner) or return
    if (log = Thread.current[:gateway_log])
      File.open(log,"a") do |f|
        f.puts JSON.generate(source:Digest::SHA256.hexdigest(node.loc.expression.source),boot:Thread.current[:gateway_boot],
          receiver:decls,contracts:types.map(&:to_s),observed:,inner:,result:,
          assumes:"unchanged core and complete dispatch, no overrides, checked block result on each normal exit")
      end
    end
    result
  end

  module SteepArm
    include MapProjection
    def body_type(node,typing,parents)
      raw = super
      return raw unless Thread.current[:project_blocks] && raw.include?("untyped")
      project_candidate(node,raw) do |send,body|
        call = typing.call_of(node: node)
        [call.respond_to?(:method_decls) ? call.method_decls.map { _1.method_name.to_s } : [],value_type(body,typing,parents)]
      end || raw
    end
  end

  module ScarpArm
    include MapProjection
    def results(paths = [])
      rows = super
      return rows unless Thread.current[:project_blocks]
      files = files_with_results
      rows.map do |row|
        next row unless !row.singleton && row.body.include?("[untyped]") && files.key?(row.path)
        root,parents = tree(row.path)
        defs = [root,*parents.keys].compact.select { _1.type == :def && _1.location.line == row.line && _1.children.first.to_s == row.name }
        next row unless defs.one?
        result = project_candidate(defs.first.children.last,row.body) do |send,body|
          calls = files.fetch(row.path).fetch("calls",[]).reject { _1["built"] }
          lookup = lambda do |target|
            matches = calls.select { range_in(_1) == range_of(target) && _1["method_name"] == target.children[1].to_s }
            matches.first if matches.one? && matches.first["kind"] == "typed"
          end
          outer = lookup.call(send)
          next [[],nil] unless outer && outer["return_type"] == row.body
          inner = if body.type == :str
            "::String"
          elsif (edge = lookup.call(body)) && edge.fetch("method_decls",[]).one? && edge["arguments"].map { _1["type"] } == ["::Integer"]
            edge["return_type"]
          end
          [outer["method_decls"],inner]
        end
        result ? row.with(body:result) : row
      end
    end
  end
end
