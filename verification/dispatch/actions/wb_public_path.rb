module PublicPath
  def self.prove(call,owner,kind,ledger,mods,prior,path)
    memo=Prism::InstanceVariableOrWriteNode===call
    n=memo ? call.value : call
    return unless Prism::CallNode===n && !n.block && !n.safe_navigation?
    ids=[]
    case n.name
    when :generate_key
      return unless n.receiver&.slice=="Rails.application.key_generator"
      ids+=["Rails.application","application.key_generator","ActiveSupport::KeyGenerator#generate_key"]
      ids << owner+":closed writes:"+call.name.to_s if memo
      type="::String"
    when :generate
      return unless !memo && n.receiver&.slice=="self.class.verifier" && kind=="instance"
      file=prior+"/"+path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
      defs=RBS::Parser.parse_signature(File.read(file)).last.select { _1.name.to_s=="::"+owner }
        .flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:singleton && _1.name==:verifier }
      return unless defs.one? && defs.first.overloads.one? && defs.first.overloads.first.method_type.type.return_type.to_s=="::ActiveSupport::MessageVerifier"
      ids+=[Digest::SHA256.file(file).hexdigest,owner+".verifier","ActiveSupport::MessageVerifier#generate"]
      type="::String"
    when :signed_id,:update_column
      return unless !memo && !n.receiver && kind=="instance"
      hosts=ledger["orders"].select { !_1["single"] && _1["chain"].include?(owner) }
      return unless hosts.any? && hosts.all? { _1["ok"] && mods[_1["host"]] }
      ids+=hosts.map { _1["host"]+":lookup" }+["ActiveRecord##{n.name}"]
      type=n.name==:signed_id ? "::String" : "bool"
    else
      return
    end
    [type,ids]
  end
end
