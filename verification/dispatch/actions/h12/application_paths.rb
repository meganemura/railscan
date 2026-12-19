require "prism"
require "json"
require "digest"

# Restricted normal exits only. No evaluation of application source.
def infer(node, known)
  case node
  when Prism::StringNode then ["::String", ["literal"]]
  when Prism::TrueNode, Prism::FalseNode then ["bool", ["literal"]]
  when Prism::OrNode
    if env_read?(node.left) && node.right.is_a?(Prism::StringNode)
      ["::String", ["ENV[]:String?", "fallback"]]
    end
  when Prism::CallNode
    return if node.block || node.safe_navigation?
    args = node.arguments&.arguments || []
    if node.receiver.nil? && args.empty?
      entry = known[node.name.to_s]
      return [entry[:type], entry[:needs] + ["self.#{node.name}"]] if entry
    elsif node.name == :== && env_read?(node.receiver) && args.one? && args.first.is_a?(Prism::StringNode)
      return ["bool", ["ENV[]:String?", "String/NilClass#=="]]
    elsif node.name == :downcase && args.empty? ||
          node.name == :gsub && args.size == 2 && args.first.is_a?(Prism::RegularExpressionNode) && args.last.is_a?(Prism::StringNode)
      type, deps = infer(node.receiver, known)
      return [type, deps + ["String##{node.name}"]] if type == "::String"
    end
  end
end

def env_read?(node)
  node.is_a?(Prism::CallNode) && node.receiver&.slice == "ENV" && node.name == :[] &&
    !node.block && !node.safe_navigation? && node.arguments&.arguments&.size == 1 &&
    node.arguments.arguments.first.is_a?(Prism::StringNode)
end

root, source, baseline = ARGV
source ||= "tmp/ix136/config/application.rb"
baseline ||= "tmp/pre-app/_application_object.rbs"
parse = Prism.parse_file(source)
raise if parse.failure?
groups = parse.value.statements.body.grep(Prism::SingletonClassNode).select { |n| n.expression.slice == "Rails.application" }
raise unless groups.one? && groups.first.body.is_a?(Prism::StatementsNode)
defs = groups.first.body.body
raise unless defs.all? { |n| n.is_a?(Prism::DefNode) && !n.receiver } && defs.map(&:name).uniq.size == defs.size
rbs = File.read(baseline)
raise unless rbs.include?("class ApplicationObject < ")
held = ENV.fetch("HOLD", "").split(",")
known = {}
defs.size.times do
  before = known.size
  defs.each do |n|
    name = n.name.to_s
    next if known.key?(name) || n.parameters || !n.body.is_a?(Prism::StatementsNode) || n.body.body.size != 1
    signature = "    def #{name}: () ?{ (?) -> untyped } -> "
    next unless rbs.lines.count { |line| line == signature + "untyped\n" } == 1
    type, deps = infer(n.body.body.first, known)
    next unless type
    needs = (deps + ["boot_identity", "core_lookup", "no_refinement", "self.#{name}",
                     "body:#{Digest::SHA256.hexdigest(n.slice)}"]).uniq
    next if needs.intersect?(held)
    known[name] = {type:, needs:, line: n.location.start_line}
    rbs.sub!(signature + "untyped\n", signature + type + "\n")
  end
  break if known.size == before
end
open_names = defs.map { |n| n.name.to_s } - known.keys
File.write("#{root}/sig/sigfactory/_application_object.rbs", rbs)
File.write("#{root}/app_paths.json", JSON.pretty_generate({
  source:, pins: [source, baseline].map { |p| Digest::SHA256.file(p).hexdigest },
  conditional: known, held:, unsupported_or_held: open_names
}))
p [known.size, defs.size, open_names]
