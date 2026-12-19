require "prism"
require "json"
require "digest"

def slices(src)
  ast = Prism.parse(src)
  raise if ast.failure?
  queue = [ast.value]
  rows = []
  until queue.empty?
    node = queue.pop
    queue.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::DefNode) && node.body.is_a?(Prism::StatementsNode)
    first = node.body.body.first
    next unless first.is_a?(Prism::LocalVariableWriteNode) && first.value.is_a?(Prism::IntegerNode)
    next if first.value.value.negative?
    key = first.name
    all = [node]
    all.each { |part| all.concat(part.compact_child_nodes) }
    next if all.any? do |part|
      part != first && part.respond_to?(:name) && part.name == key && !part.is_a?(Prism::LocalVariableReadNode)
    end
    next if all.grep(Prism::CallNode).any? { |part| %i[binding eval local_variable_set].include?(part.name) }
    all.grep(Prism::CallNode).each do |part|
      next unless part.name == :[] && part.receiver.is_a?(Prism::LocalVariableReadNode)
      next unless part.location.start_offset > first.location.end_offset && !part.block
      next unless part.slice == "#{part.receiver.name}[0, #{key}]"
      count = part.arguments.arguments.last
      next unless count.is_a?(Prism::LocalVariableReadNode) && count.name == key
      rows << {offset: part.location.start_offset, key: part.slice, length: first.value.value,
               origin: first.location.start_offset, needs: %w[no_hidden_local_mutation standard_string_slice stable_binding]}
    end
  end
  rows
end

if $PROGRAM_NAME == __FILE__
  root = ARGV.fetch(0)
  rows = {}
  Dir.chdir(root) do
    Dir["app/**/*.rb"].sort.each do |file|
      src = File.read(file)
      found = slices(src).reject { |r| r[:needs].include?(ENV["HOLD"]) }
      rows[file] = {pin: Digest::SHA256.hexdigest(src), reads: found} unless found.empty?
    end
    File.write("slices.json", JSON.pretty_generate(rows))
    File.write("slices.tsv", rows.map do |file, data|
      lines = data[:reads].map { |r| [r[:offset],r[:key],"zero_slice"].join("\t") }
      [file,*lines].join("\n") + "\n\n" + File.read(file)
    end.join("\0"))
  end
  p rows.keys
end
