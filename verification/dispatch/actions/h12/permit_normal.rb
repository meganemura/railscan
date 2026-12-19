require "json"
require "prism"
require "digest"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
records=[]
rows=[]
report="#{out}/zipread.json"
JSON.parse(File.read(report))["files"].each do |f|
  path=f["path"]
  next unless path.start_with?("app/controllers/") && path.end_with?(".rb")
  src=File.read("#{out}/#{path}")
  lines=[]
  Prism.parse(src).value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:permit && n.slice.start_with?("params.require(")
      r=n.receiver
      raise unless r.name==:require && r.receiver.slice=="params" && !n.block && !r.block && r.arguments.arguments.one? && Prism::SymbolNode===r.arguments.arguments.first
      key=r.arguments.arguments.first.slice
      offset=n.location.start_offset
      decls=f.fetch("calls").select{|c|c["start"]["line"]==n.location.start_line && c["start"]["column"]==n.location.start_column}
      raise unless decls.one?{|c|c["method_decls"]==["::ActionController::Parameters#require"]} && decls.one?{|c|c["method_name"]=="permit" && c["kind"]=="untyped"}
      needs=%W[standard_request stable_require closed_value_domain parameters_permit no_other_permit no_missing_dispatch #{key}]
      active=(held & needs).empty?
      rows<<{path:,offset:,pin:Digest::SHA256.hexdigest(src),needs:,active:,key:,verified:false}
      lines<<[offset,"params.require(","::ActionController::Parameters"].join("\t") if active
    end
    false
  end
  records<<[path,*lines].join("\n")+"\n\n"+src unless lines.empty?
end
raise rows.size.to_s unless rows.size==13
sig=File.read("tmp/pre-store/parameters.rbs")
unless held.include?("parameters_permit")
  raise unless sig.sub!(/^(  def permit: .* -> )untyped$/){$1+"::ActionController::Parameters"}
end
%w[merge except].each do |op|
  next if held.include?(op)
  raise unless sig.sub!(/^(  def #{op}: .* -> )untyped$/){$1+"::ActionController::Parameters"}
end
File.write("#{out}/sig/sigfactory/action_controller/parameters.rbs",sig)
File.write("#{out}/permits.tsv",records.join("\0"))
File.write("#{out}/permit-normal.json",JSON.pretty_generate({held:,rows:,base:Digest::SHA256.file(report).hexdigest}))
ctor=File.read("tmp/pre-store/invitation_request.rbs")
if rows.any?{|r|r[:active] && r[:key]==":invitation_request"} && !held.include?("scalar_constructor")
  raise unless ctor.sub!(/^  def self.new: .*$/){|line|line+"\n              | ((::ActionController::Parameters & ::_AllowedParameters) attributes) -> (::InvitationRequest & ::InvitationRequest::_Unsaved)"}
end
File.write("#{out}/sig/sigfactory/invitation_request.rbs",ctor)
pin=Digest::SHA256.file("#{out}/app/controllers/mod/mail_messages_controller.rb").hexdigest
raise unless pin=="9d2d42d971231ee2a2ddbffbdc612f8f4f40a6dbac2305defde7d30796df03ba"
controller=File.read("tmp/pre-store/mail_messages_controller.rbs")
model=File.read("tmp/pre-store/mod_mail_message.rbs")
needs=%w[expect_single_hash merge permission_copy scalar_constructor stable_mail_helper]
if (held & needs).empty?
  raise unless controller.sub!(/^(  private def mod_mail_message_params: .* -> ).*$/){$1+"(::ActionController::Parameters & ::_MailParams)"}
  controller<< <<~RBS

    interface ::_MailParams
      def merge: (untyped) -> (::ActionController::Parameters & ::_AllowedParameters)
    end
  RBS
  raise unless model.sub!(/^  def self.new: .*$/){|line|line+"\n              | ((::ActionController::Parameters & ::_AllowedParameters) attributes) -> (::ModMailMessage & ::ModMailMessage::_Unsaved)"}
end
File.write("#{out}/sig/sigfactory/mod/mail_messages_controller.rbs",controller)
File.write("#{out}/sig/sigfactory/mod_mail_message.rbs",model)
File.write("#{out}/mail-merge.json",JSON.pretty_generate({pin:,needs:,held:,verified:false}))
