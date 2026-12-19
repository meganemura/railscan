module SlotPatch
  def self.apply(prior,out,data,table,edits)
    seen=[]
    Dir.glob("**/*.rbs",base:prior).each do |path|
      file="#{prior}/#{path}"
      raise unless Digest::SHA256.file(file).hexdigest==data["signatures"].fetch(path)
      src=File.read(file)
      next unless edits.any? { |key,| [key.last, "`#{key.last}`"].any? { |name| src.include?("def #{key[1] ? "self." : ""}#{name}:") } }
      changes=[]
      RBS::Parser.parse_signature(src).last.each do |decl|
        next unless decl.respond_to?(:members)
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          key=[decl.name.to_s,m.kind==:singleton,m.name.to_s]
          edits.select { _1.first==key }.each do |e|
            _,param,type=e
            raise if seen.include?(e) || !m.overloads.one?
            mt=m.overloads.first.method_type.type
            dest=table.fetch(key)
            if param
              arg=(mt.required_positionals + mt.optional_positionals + [mt.rest_positionals].compact).find { _1.name.to_s==param }
              raise unless arg && arg.name.to_s==param && dest["params"].fetch(param)==false
              dest["params"][param]=true
              loc=arg.type.location
            else
              raise if dest["result"]
              dest["result"]=true
              loc=mt.return_type.location
            end
            raise unless loc.source=="untyped"
            changes << [loc.start_pos,type]
            seen << e
          end
        end
      end
      changes.sort.reverse_each { |i,t| src[i,7]=t }
      RBS::Parser.parse_signature(src)
      File.write("#{out}/#{path}",src)
      data["signatures"][path]=Digest::SHA256.hexdigest(src)
    end
    raise unless seen.size==edits.size
  end
end
