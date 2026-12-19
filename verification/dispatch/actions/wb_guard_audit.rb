require "prism"
require "json"
require "digest"
root,ledger=ARGV
proof=JSON.parse(File.read(ledger))
raise unless proof.fetch("stable")=="1" && !proof["held"]
owner="app/models/oauth/device_grant.rb"
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success?
refs=paths.flat_map do |f|
  File.readlines(root+"/"+f).each_with_index.filter_map { |s,i| [f,i+1] if s.match?(/\braw_approval_code\b/) }
end
raise unless refs==[29,69,73,75,110].map { |i| [owner,i] }
tree=Prism.parse_file(root+"/"+owner)
raise unless tree.success?
queue=[tree.value]
calls=[]
until queue.empty?
  n=queue.shift
  queue.concat(n.compact_child_nodes)
  calls << n if Prism::CallNode===n && n.location.start_line==110
end
raise unless calls.map(&:name)==[:raw_approval_code,:format_code,:class,:raw_approval_code]
raise unless Prism::SelfNode===calls[2].receiver && calls[1].receiver.equal?(calls[2])
raise unless calls[1].arguments.arguments==[calls.last]
raise unless [calls.first,calls.last].all? { |c| !c.receiver && !c.arguments && !c.block }
puts JSON.generate(ledger:Digest::SHA256.file(ledger).hexdigest,refs:refs,
  evaluation:calls.values_at(0,2,3,1).map(&:name),requires:"standard Object#class, no external writes, no dynamic entries, stable accessor")
