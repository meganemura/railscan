require "prism"
require "json"
require "digest"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
file="app/controllers/hats_controller.rb"
src=File.read("#{root}/#{file}")
digest=Digest::SHA256.hexdigest(src)
raise unless digest=="7ae68cff986e879f83ad7792b21a39ad670430aeba0512a87f13431417d19cfe"
witness={
  doff_by_user: [80,"user"],
  only_hat_user_or_moderator: [80,"user"],
  update_in_place: [38,"update"],
  update_by_recreating: [61,"user_id"]
}
proof=[]
rows=[]
tree=Prism.parse(src)
raise if tree.failure?
walk=lambda do |n,scope,parent|
  scope=n.name if Prism::DefNode===n
  if Prism::InstanceVariableReadNode===n && n.name==:@hat && Prism::CallNode===parent && parent.receiver.equal?(n)
    line=n.location.start_line
    first,selector=witness.fetch(scope)
    raise first.to_s unless src.lines[first-1].include?("@hat.#{selector}")
    offset=n.location.start_offset
    deps=%W[before_find_hat normal_hat_or_nil no_nil_#{selector} stable_hat]
    deps<< "callback_order" if scope==:doff_by_user
    dominated=scope==:doff_by_user || line>first
    active=dominated && !deps.intersect?(held)
    proof<<{scope:,line:,offset:,selector:,first:,deps:,dominated:,active:}
    rows<<"#{offset}\t@hat\t::Hat" if active
  end
  n.compact_child_nodes.each{|c|walk.call(c,scope,n)}
end
walk.call(tree.value,nil,nil)
File.write("#{root}/hat172-proof.json",JSON.pretty_generate({file:,digest:,proof:}))
File.write("#{root}/hat172.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre172.tsv",File.read(ENV.fetch("CHAIN_INPUT","tmp/pre172.tsv")))
ARGV.replace([root,"pre172","hat172"])
load File.join(__dir__,"merge_sites.rb")
