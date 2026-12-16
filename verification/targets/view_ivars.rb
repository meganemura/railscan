# Measure only: how many instance variable reads in the compiled
# templates of one controller have a type decided for that controller.
require "json"
require "prism"
require "sigfactory/facts"
app = ARGV.fetch(0)
facts = Sigfactory::Facts.load(File.join(app, ".sigfactory/facts.json"))
results = JSON.parse(File.read(File.join(app, ".sigfactory/results.json")))
rows = results.fetch("variables").to_h { [[_1["owner"], _1["name"]], _1] }
supers = facts.namespaces.to_h { [_1.name.delete_prefix("::"), _1.superclass&.delete_prefix("::")] }
controllers = facts.controllers.to_h { [_1.name.delete_prefix("::"), _1] }
counts = Hash.new { |h, k| h[k] = { vars: Set.new, reads: 0 } }
facts.templates.each do |t|
  next unless t.code
  owners = t.owners
  kind = owners.size == 1 ? "one owner" : (owners.empty? ? "no owner" : "several owners")
  reads = []
  stack = [Prism.parse(t.code).value]
  while (n = stack.pop)
    reads << n.name.to_s if n.is_a?(Prism::InstanceVariableReadNode)
    stack.concat(n.compact_child_nodes)
  end
  reads.reject! { _1.start_with?("@output_buffer", "@virtual_path", "@_") }
  reads.each do |name|
    cls = if kind != "one owner" then kind
          else
            c = owners.first.delete_prefix("::")
            row = nil
            k = c
            while k && !row
              row = rows[["::#{k}", name]]
              k = supers[k]
            end
            if !controllers.key?(c) then "owner is no controller"
            elsif !row then "no decided row"
            elsif !row["type"] then "untyped: #{row["reason"].to_s[0, 60]}"
            elsif row["type"].match?(/\bnil\b|\?\z/) then "typed with nil"
            else "typed, no nil"
            end
          end
    key = cls.start_with?("untyped") ? "untyped" : cls
    counts[key][:vars] << [owners.first, name]
    counts[key][:reads] += 1
  end
end
counts.sort.each { |k, v| puts format("%-24s vars %4d reads %5d", k, v[:vars].size, v[:reads]) }
