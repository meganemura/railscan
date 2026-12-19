require_relative "normal"
require "json"

# Static direct wrappers. These are candidates until bound to effective boot
# definitions and the complete execution scope of each invocation.
def direct(root)
  rows = []
  Dir.glob("#{root}/app/models/**/*.rb").sort.each do |path|
    src = File.read(path)
    parsed = Prism.parse(src)
    raise path unless parsed.success?
    parsed.value.statements.body.grep(Prism::ClassNode).each do |klass|
      next unless klass.superclass&.slice == "ApplicationRecord" && klass.body
      klass.body.body.grep(Prism::DefNode).each do |node|
        next unless node.receiver.is_a?(Prism::SelfNode)
        call = node.body&.is_a?(Prism::StatementsNode) && node.body.body.one? && node.body.body.first
        next unless call.is_a?(Prism::CallNode) && !call.receiver && [:find_by!, :find_by].include?(call.name)
        key = node.parameters&.requireds&.first&.slice
        next unless key&.match?(/\A[a-z_]\w*\z/)
        api = call.name.to_s
        next unless ["#{api} #{key}:", "#{api}(#{key}: #{key})"].include?(call.slice)
        next unless node.slice == "def self.#{node.name}(#{key})\n    #{call.slice}\n  end"
        rows << {owner:"::#{klass.constant_path.slice}",method:node.name.to_s,api:,file:path.delete_prefix(root+"/"),
          digest:Digest::SHA256.hexdigest(src),span:[node.location.start_offset,node.location.end_offset],
          required:Normal.dependencies(api)-["kernel_dispatch"],accepted:false}
      end
    end
  end
  rows
end

def project(rows, lost)
  rows.map do |r|
    needs = r[:required]
    gaps = needs & (lost.fetch(r[:owner],[]) + lost.fetch("*",[]))
    # Direct syntax has no reflective dispatch hop.
    evidence = (Normal.dependencies(r[:api])-gaps).to_h { [_1,true] }
    type,missing = Normal.solve(r[:owner],r[:api],evidence)
    r.merge(conditional:type,missing:)
  end
end
rows = direct(ARGV.fetch(0))
raise unless rows.size == 6 && rows.count { _1[:api] == "find_by!" } == 5
full = project(rows,{})
rows.each do |row|
  row[:required].each do |dep|
    reduced = project(rows,{row[:owner]=>[dep]})
    raise unless full.zip(reduced).count { |a,b| a != b } == 1
  end
end
raise unless project(rows,{"*"=>["raise_on_miss"]}).count { _1[:conditional] } == 1
raise unless project(rows,{"*"=>["nil_on_miss"]}).count { _1[:conditional] } == 5
raise unless project(rows,{"*"=>["relation_scope"]}).none? { _1[:conditional] }
raise unless project(rows,{"*"=>["persisted","id","row_exists"]}) == full
puts JSON.pretty_generate(full)
