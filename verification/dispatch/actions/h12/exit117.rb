require "digest"
require "prism"
require "json"
module Exit117
  def self.scan(src)
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value.breadth_first_search do |n|
      next false unless Prism::DefNode === n && Prism::StatementsNode === n.body
      active = {}
      n.body.body.each do |stmt|
        stack = [stmt]
        until stack.empty?
          item = stack.shift
          next if [Prism::DefNode,Prism::ClassNode,Prism::ModuleNode,Prism::LambdaNode,Prism::BlockNode,Prism::SingletonClassNode].any? { |k| k === item }
          if Prism::CallNode === item && Prism::InstanceVariableReadNode === item.receiver && active.key?(item.receiver.name)
            yield item,*active[item.receiver.name]
          end
          stack.concat(item.compact_child_nodes)
        end
        next unless Prism::IfNode === stmt && !stmt.subsequent && stmt.statements
        guard = stmt.predicate
        next unless Prism::CallNode === guard && guard.name==:! && Prism::InstanceVariableReadNode === guard.receiver
        exit_node = stmt.statements.body.last
        deps = %w[standard_negation no_hidden_write no_escape_or_reentry]
        if Prism::AndNode === exit_node && Prism::CallNode === exit_node.left && exit_node.left.name==:render && !exit_node.left.receiver
          deps << "truthy_render"
          exit_node = exit_node.right
        end
        next unless Prism::ReturnNode === exit_node
        var = guard.receiver.name
        next if n.body.breadth_first_search { |x| x.location.start_offset>guard.location.start_offset && x.respond_to?(:name) && x.name==var && x.type.to_s.include?("write") }
        active[var] = [guard.location.start_offset,deps]
      end
      false
    end
  end
end
return unless __FILE__ == $0
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
facts = []
records = []
JSON.parse(File.read("#{root}/guard116.json")).fetch("files").each do |f|
  file = f["path"]
  next unless file.start_with?("app/") && f["kind"]=="ruby"
  src = File.read("#{root}/#{file}")
  lines = []
  Exit117.scan(src) do |call,start,deps|
    pos = [call.location.start_line,call.location.start_column]
    matches = f["calls"].select { |c| c["start"].values_at("line","column")==pos && c["method_name"]==call.name.to_s }
    next unless matches.one? && matches.first["kind"]=="no_method"
    owner = matches.first["receiver_type"][/\A\((::[A-Z]\w*(?:::\w+)*) \| nil\)\z/,1]
    next unless owner
    offset = call.receiver.location.start_offset
    facts << {file:,pin:Digest::SHA256.hexdigest(src),start:,offset:,owner:,deps:}
    lines << "#{offset}\t#{call.receiver.name}\tnonnull:#{owner}" unless held.intersect?(deps)
  end
  records << [file,*lines].join("\n")+"\n\n"+src unless lines.empty?
end
File.write("#{root}/exit117-proof.json",JSON.pretty_generate({facts:,held:}))
File.write("#{root}/exit.tsv",records.join("\0"))
File.write("#{root}/preexit.tsv",File.read("tmp/pre-exit117.tsv"))
p facts.map { |f| f[:file] }.tally
ARGV.replace([root,"preexit","exit"])
load File.join(__dir__,"merge_sites.rb")
