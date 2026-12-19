require "json"
require "prism"
require "digest"
root = ARGV.fetch(0)
report = "#{root}/finder41.json"
held = ENV.fetch("HOLD", "").split(",")
rows = []
proof = JSON.parse(File.read("#{root}/finder41-proof.json"))
active = proof.fetch("active") && !proof.fetch("required").intersect?(held)
JSON.parse(File.read(report)).fetch("files").each do |f|
  calls = Array(f["calls"]).select { |c| c["method_decls"] == ["::StoryFinder#find_story"] && c["return_type"].to_s.include?("::Story") }
  next if calls.empty?
  file = f["path"]
  next unless active && file == "app/controllers/stories_controller.rb"
  raise unless Digest::SHA256.file("#{root}/#{file}").hexdigest == "cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"
  tree = Prism.parse_file("#{root}/#{file}")
  raise if tree.failure?
  tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
    klass.body.body.grep(Prism::DefNode).each do |method|
      next unless method.body.is_a?(Prism::StatementsNode)
      assignment, check, *tail = method.body.body
      next unless assignment.is_a?(Prism::LocalVariableWriteNode) && assignment.value.is_a?(Prism::IfNode)
      branch = assignment.value
      next unless branch.statements.body.one? && branch.statements.body.first.is_a?(Prism::StringNode)
      next unless branch.predicate.slice == "!(story = find_story)"
      write = branch.predicate.receiver.body.body.first
      next unless write.is_a?(Prism::LocalVariableWriteNode) && write.name == :story && write.value.slice == "find_story"
      loc = write.value.location
      next unless calls.one? { |c| c["start"].values_at("line","column") == [loc.start_line,loc.start_column] }
      next unless check.is_a?(Prism::IfNode) && check.predicate.is_a?(Prism::LocalVariableReadNode)
      next unless check.predicate.name == assignment.name && check.statements.body.last.is_a?(Prism::ReturnNode)
      next if check.subsequent || assignment.name == write.name
      nodes = [method]
      nodes.each { |n| nodes.concat(n.compact_child_nodes) }
      next if nodes.any? do |n|
        n.respond_to?(:name) && n.name == write.name && !n.equal?(write) && !n.is_a?(Prism::LocalVariableReadNode)
      end
      nodes.grep(Prism::LocalVariableReadNode).each do |read|
        next unless read.name == write.name && read.location.start_offset > check.location.end_offset
        needs = %w[stable_local standard_not truthy_error mandatory_return no_hidden_writes]
        next if needs.intersect?(held)
        rows << {file:, method: method.name, offset: read.location.start_offset, key: read.slice,
                 origin: loc.start_offset, guard: check.location.start_offset, needs:}
      end
    end
  end
end
File.write("#{root}/finder_guard.json", JSON.pretty_generate({pin: Digest::SHA256.file(report).hexdigest, rows:}))
File.write("#{root}/finder_guard.tsv", rows.group_by { |r| r[:file] }.map do |file, group|
  lines = group.map { |r| [r[:offset], r[:key], "guard_exit:::Story"].join("\t") }
  [file,*lines].join("\n") + "\n\n" + File.read("#{root}/#{file}")
end.join("\0"))
p rows.group_by { |r| r[:method] }.transform_values(&:size)
