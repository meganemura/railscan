require "prism"
require "digest"
require "json"

def send_form?(n, name)
  n.is_a?(Prism::CallNode) && n.name == name && !n.block && !n.safe_navigation? && n.arguments
end

def contract(n)
  if send_form?(n,:expect) && n.receiver&.slice == "params"
    args = n.arguments.arguments
    return unless args.one? && args.first.is_a?(Prism::KeywordHashNode) && args.first.elements.one?
    pair = args.first.elements.first
    return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
    fields = pair.value
    return unless fields.is_a?(Prism::ArrayNode) && !fields.elements.empty? && fields.elements.all? { |v| v.is_a?(Prism::SymbolNode) }
    %w[controller_params expect_explicit_arrays one_required_hash]
  elsif send_form?(n,:merge) && n.arguments.slice.match?(/\A\w+: @\w+\.\w+\z/)
    permit = n.receiver
    return unless send_form?(permit,:permit) && permit.arguments.arguments.all? { |a| a.is_a?(Prism::SymbolNode) }
    req = permit.receiver
    return unless send_form?(req,:require) && req.receiver&.slice == "params"
    return unless req.arguments.arguments.one? && req.arguments.arguments.first.is_a?(Prism::SymbolNode)
    %w[controller_params single_require ordinary_request_values only_parameters_permit standard_merge]
  end
end
if $PROGRAM_NAME == __FILE__
  root = ARGV.fetch(0)
  held = ENV.fetch("HOLD","").split(",")
  evidence = []
  Dir["tmp/pre-params42/**/*_controller.rbs"].sort.each do |sig|
    path = sig.delete_prefix("tmp/pre-params42/")
    file = "#{root}/app/controllers/#{path.delete_suffix(".rbs")}.rb"
    tree = Prism.parse_file(file)
    raise if tree.failure?
    text = File.read(sig)
    tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
      next unless text.lines.any? { |l| l.start_with?("class ::#{klass.constant_path.slice} < ") }
      klass.body.body.grep(Prism::DefNode).each do |method|
        next if method.receiver || method.parameters || !method.body.is_a?(Prism::StatementsNode) || !method.body.body.one?
        needs = contract(method.body.body.first) or next
        active = !needs.intersect?(held)
        signature = "private def #{method.name}: () ?{ (?) -> untyped } -> untyped"
        next unless text.include?(signature)
        text.sub!(signature, signature.sub(/untyped$/, "::ActionController::Parameters")) if active
        evidence << {file:, owner: klass.constant_path.slice, line: method.location.start_line, name: method.name,
                     active:, needs:, pins: [file,sig].map { |f| Digest::SHA256.file(f).hexdigest }}
      end
    end
    File.write("#{root}/sig/sigfactory/#{path}", text)
  end
  File.write("#{root}/params42-proof.json", JSON.pretty_generate(evidence))
  p evidence.map { |e| e[:name] }
end
