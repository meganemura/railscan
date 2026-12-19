require "digest"
require "prism"
require "json"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
facts = []
records = []
JSON.parse(File.read("#{root}/action113.json")).fetch("files").each do |f|
  file = f["path"]
  next unless file.start_with?("app/") && f["kind"]=="ruby"
  src = File.read("#{root}/#{file}")
  tree = Prism.parse(src)
  raise unless tree.success?
  lines = []
  tree.value.breadth_first_search do |node|
    next false unless Prism::IfNode === node
    guard = node.predicate
    guard = guard.left while Prism::AndNode === guard
    next false unless Prism::InstanceVariableReadNode === guard
    owner = nil
    node.breadth_first_search do |call|
      next false unless Prism::CallNode === call && Prism::InstanceVariableReadNode === call.receiver && call.receiver.name==guard.name
      read = call.receiver
      region = [node.predicate,node.statements].compact.find { |r| read.location.start_offset>=r.location.start_offset && read.location.end_offset<=r.location.end_offset }
      next false unless region && read.location.start_offset>guard.location.start_offset
      next false if node.breadth_first_search { |n| n.respond_to?(:name) && n.name==guard.name && n.type.to_s.include?("write") }
      pos = [call.location.start_line, call.location.start_column]
      matches = f["calls"].select { |c| c["start"].values_at("line","column")==pos && c["method_name"]==call.name.to_s }
      next false unless matches.one? && matches.first["kind"]=="no_method"
      owner = matches.first["receiver_type"][/\A\((::[A-Z]\w*(?:::\w+)*) \| nil\)\z/,1]
      next false unless owner
      offset = read.location.start_offset
      deps = ["ordinary_truthiness","no_escape_or_reentry","no_hidden_write","#{file}@#{guard.location.start_offset}"]
      ok = !held.intersect?(deps)
      facts << {file:,pin:Digest::SHA256.hexdigest(src),guard:guard.location.start_offset,offset:,owner:,deps:,ok:}
      lines << "#{offset}\t#{guard.name}\tnonnull:#{owner}" if ok
      false
    end
    false
  end
  records << [file,*lines.uniq].join("\n")+"\n\n"+src unless lines.empty?
end
File.write("#{root}/guard115-proof.json",JSON.pretty_generate(facts))
File.write("#{root}/guard.tsv",records.join("\0"))
File.write("#{root}/preguard.tsv",File.read("tmp/pre-guard115.tsv"))
p facts.map { |f| f[:file] }.tally
ARGV.replace([root,"preguard","guard"])
load File.join(__dir__,"merge_sites.rb")
