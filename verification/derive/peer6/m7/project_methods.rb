def project_methods(base,out,models,domain,names,libraries)
  Dir.mkdir(out)
  FileUtils.cp_r("#{base}/sig",out)
  FileUtils.cp("#{base}/certificate.json",out)
  rows=[]
  Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
    s=File.read(path)
    edits=[]
    RBS::Parser.parse_signature(s).last.each do |decl|
      next unless decl.respond_to?(:members)
      owner=decl.name.to_s
      next if libraries.include?(owner)
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        name=m.name.to_s
        next unless names.include?(name)
        raise unless m.kind==:instance
        hosts=if models.include?(owner)
                [owner]
              else
                one(domain.select{|x|x.values_at("iface","name")==[owner,name]}).fetch("hosts")
              end
        mt=one(m.overloads).method_type
        raise mt.to_s unless mt.type.return_type.is_a?(RBS::Types::Bases::Any)
        loc=mt.location
        edits<<[loc.start_pos,loc.end_pos,yield(mt.to_s)]
        rows<<{owner:,name:,hosts:,before:mt.to_s}
      end
    end
    edits.sort.reverse_each{|i,j,text|s[i...j]=text}
    File.write(path,s) unless edits.empty?
  end
  rows
end
