load File.join(__dir__,"auth173.rb")
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
proof=[]
%w[settings_controller mod_mail_messages_controller user mod_mail_message].each do |name|
  base=File.read("tmp/pre160/#{name}.rbs")
  needs=case name
  when "settings_controller","user" then %w[ordinary_request single_require standard_permit allowed_update]
  else %w[ordinary_request single_expect permitted_merge collection_new scalar_id]
  end
  active=!needs.intersect?(held)
  body=base.lines.map.with_index(1) do |line,n|
    case [name,n]
    when ["user",793]
      raise unless line.include?("attributes) -> bool")
      line+"            | ((::ActionController::Parameters & ::_AllowedParameters) attributes) -> bool\n"
    when ["mod_mail_message",457]
      raise unless line.include?("attributes)")
      line+"         | ((::ActionController::Parameters & ::_AllowedParameters) attributes) -> (::ModMailMessage & ::ModMailMessage::_Unsaved)\n"
    else
      line.sub(/(private def (?:user|mod_mail_message)_params: .+ -> \(::ActionController::Parameters)\)$/,'\1 & ::_AllowedParameters)')
    end
  end.join
  raise name if base==body
  if name=="user" && File.read("#{root}/auth173.tsv").include?("::_TransientToken")
    extra="\ninterface _TransientToken\n  def session_token=: (nil) -> nil\nend\n"
    body+=extra
    base+=extra
  end
  proof<<{name:,needs:,active:,base:Digest::SHA256.hexdigest(base)}
  File.write("#{root}/sig/sigfactory/#{name}.rbs",active ? body : base)
end
File.write("#{root}/allowed174-proof.json",JSON.pretty_generate(proof))
