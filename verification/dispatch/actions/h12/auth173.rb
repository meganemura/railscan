require "prism"
require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
auth="app/controllers/concerns/authenticatable.rb"
sha=Digest::SHA256.file("#{root}/#{auth}").hexdigest
raise unless sha=="31646e24fc3a68696741d4a344399d7658041f74fe6ae6bb5cd7add331e40917"
proof=[]
records=[]
Dir["#{root}/app/controllers/*_controller.rb"].sort.each do |path|
  file=path.delete_prefix("#{root}/")
  src=File.read(path)
  tree=Prism.parse(src)
  raise if tree.failure?
  klass=tree.value.statements.body.first
  next unless Prism::ClassNode===klass && klass.superclass&.slice=="ApplicationController"
  registration=klass.body&.body&.first
  next unless Prism::CallNode===registration && registration.slice.match?(/\Abefore_action :require_logged_in_user(?:, :show_title_h1)?\z/)
  next if src.match?(/skip_.*action|def (authenticate_user|require_logged_in_user)\b/)
  rows=[]
  klass.body.body.each do |meth|
    break if Prism::CallNode===meth && %i[private protected].include?(meth.name)
    next unless Prism::DefNode===meth && !meth.receiver && Prism::StatementsNode===meth.body
    meth.body.body.each do |stmt|
      break if stmt.slice.match?(/@user\s*=(?!=)|reset_session/)
      stack=[stmt]
      while n=stack.pop
        next if Prism::BlockNode===n || Prism::LambdaNode===n || Prism::DefNode===n
        stack.concat(n.compact_child_nodes)
        next unless Prism::CallNode===n && Prism::InstanceVariableReadNode===n.receiver && n.receiver.slice=="@user"
        offset=n.receiver.location.start_offset
        transient=n.name==:session_token= && n.slice=="@user.session_token = nil"
        next if n.name==:session_token= && !transient
        deps=%W[fresh_controller session_user authenticatable_lookup before_chain performed_halt stable_user closed_actions #{klass.constant_path.slice}]
        deps+=%w[generated_writer write_from_user] if transient
        # Normal save! must have run before_save and assigned a String.
        deps+=%w[successful_save callback_chain token_generation] if n.name==:session_token && meth.name==:twofa_update
        active=!held.intersect?(deps)
        proof<<{file:,digest:Digest::SHA256.hexdigest(src),registration:registration.slice,method:meth.name,selector:n.name,offset:,deps:,active:}
        rows<<[offset,"@user","::User",("::_TransientToken" if transient)].compact.join("\t") if active
      end
    end
  end
  records<<[file,*rows].join("\n")+"\n\n"+src unless rows.empty?
end
File.write("#{root}/auth173-proof.json",JSON.pretty_generate({auth:,sha:,proof:}))
File.write("#{root}/auth173.tsv",records.join("\0"))
File.write("#{root}/pre173.tsv",File.read(ENV.fetch("CHAIN_INPUT","tmp/pre173.tsv")))
ARGV.replace([root,"pre173","auth173"])
load File.join(__dir__,"merge_sites.rb")
