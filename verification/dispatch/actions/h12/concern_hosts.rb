require "rbs"
require "json"
require "digest"
require "prism"
root = ARGV.fetch(0)
edges = JSON.parse(File.read("#{root}/filter_edges.json")).select { |e| e["included"] }
rows = []
edges.each do |edge|
  name = edge.fetch("lexical")
  src = "#{root}/#{edge.fetch("site").first}"
  raise unless Digest::SHA256.file(src).hexdigest == edge["source"]
  kind, line = edge["targets"].fetch(0)
  pending = [Prism.parse_file(src).value]
  readers = []
  until pending.empty?
    node = pending.pop
    if node.location.start_line == line && ((kind == "local" && node.is_a?(Prism::DefNode)) ||
        (kind == "block" && node.is_a?(Prism::BlockNode)))
      scan = [node.body]
      until scan.empty?
        part = scan.pop
        if part.is_a?(Prism::CallNode) && !part.receiver && !part.arguments
          readers << part.name.to_s
        elsif part.is_a?(Prism::CallOrWriteNode) && part.receiver.is_a?(Prism::SelfNode)
          readers << part.read_name.to_s
        end
        scan.concat(part.compact_child_nodes)
      end
    end
    pending.concat(node.compact_child_nodes)
  end
  Dir["#{root}/app/models/**/*.rb"].sort.each do |file|
    tree = Prism.parse_file(file)
    raise file if tree.failure?
    tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
      next unless klass.body
      klass.body.body.grep(Prism::CallNode).each do |call|
        next if call.receiver || call.name != :include || !call.arguments&.arguments&.any? { |arg| arg.slice == name }
        owner = klass.constant_path.slice
        sig = "#{root}/sig/sigfactory/#{File.basename(file, ".rb")}.rbs"
        decls = File.exist?(sig) ? RBS::Parser.parse_signature(File.read(sig)).last : []
        base = decls.select { |d| d.is_a?(RBS::AST::Declarations::Class) && d.name.to_s == "::#{owner}" }
        unsaved = decls.select { |d| d.is_a?(RBS::AST::Declarations::Interface) && d.name.to_s == "::#{owner}::_Unsaved" }
        confirmed = base.one? && base.first.members.grep(RBS::AST::Members::Include).any? { |m| m.name.to_s == "::#{name}" }
        reader = readers.uniq.to_h do |n|
          types = {base: base, unsaved: unsaved}.transform_values do |ds|
            ds.flat_map do |decl|
              decl.members.grep(RBS::AST::Members::MethodDefinition).select do |m|
                m.kind == :instance && m.name.to_s == n
              end.flat_map { |m| m.overloads.map { |o| o.method_type.type.return_type.to_s } }
            end
          end
          [n, types]
        end
        rows << {site: edge["site"], name:, owner:, include_line: call.location.start_line,
                 confirmed:, reader:, state_split: reader.values.any? { |v| v[:unsaved].any? && v[:base] != v[:unsaved] }, source: file,
                 pins: [file, sig].map { |p| Digest::SHA256.file(p).hexdigest if File.exist?(p) },
                 needs: %w[include_resolution boot_ancestors callback_chain subclass_closure reader_precedence schema record_state],
                 status: "candidate_only"}
      end
    end
  end
end
p rows.map { |r| r.values_at(:name, :confirmed, :state_split) }.tally
File.write("#{root}/concern_hosts.json", JSON.pretty_generate(rows))
