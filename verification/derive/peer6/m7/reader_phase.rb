require_relative "forward_catalog"
require "prism"
app,root,out=ARGV
a,b=JSON.parse(pin("#{root}/effective/effective.json","66003507dd0c1ec051fb532cdccafbd1848bd7b658e3cf94c06266a9b2bb7628"))
raise unless a==b
c=root
def signature(c,a,owner,name)
  hits=a.select{|r|JSON.parse(JSON.parse(r["key"]).first).drop(1)==[owner,"false",name]}
  raise name unless hits.one?
  key,provider=JSON.parse(hits.first["key"])
  path=JSON.parse(key).first
  decls=RBS::Parser.parse_signature(File.read("#{c}/sig/#{path}")).last
  ms=decls.select{|x|x.respond_to?(:members) && x.name.to_s==provider}.flat_map(&:members)
    .grep(RBS::AST::Members::MethodDefinition).select{|x|x.name.to_s==name && x.kind==:instance}
  raise unless ms.one?
  m=ms.first
  raise name unless hits.first["visibility"]=="public" && hits.first["branches"]==branches(m) && m.overloads.one?
  m.overloads.first.method_type.type
end
rows=[]
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  src=File.read("#{app}/#{path}")
  ast=Prism.parse(src)
  raise unless ast.success?
  ast.value.breadth_first_search do |n|
    if Prism::CallNode===n && %i[attr_reader attr_accessor].include?(n.name)
      klass=ast.value.statements.body.find{|x|Prism::ClassNode===x && x.body.body.include?(n)}
      raise path unless klass && !n.receiver && !n.block
      owner="::"+klass.constant_path.slice
      n.arguments.arguments.each do |sym|
        raise unless Prism::SymbolNode===sym
        name=sym.unescaped
        reader=signature(c,a,owner,name)
        type=reader.return_type.to_s
        raise unless reader.required_positionals.empty? && %w[::String ::String? ::Array[::String] ::Symbol].include?(type)
        nullable=type.end_with?("?")
        if n.name==:attr_accessor
          writer=signature(c,a,owner,name+"=")
          value=writer.required_positionals.fetch(0).type.to_s
          raise unless writer.return_type.to_s==value && %w[::String ::String?].include?(value) && type=="::String?"
          phase=value.end_with?("?") ? "nullableSetter" : "setter"
          rhs=name+"="
        else
          ctor=klass.body.body.grep(Prism::DefNode).select{|x|x.name==:initialize}
          raise unless ctor.one?
          writes=ctor.first.body.body.grep(Prism::InstanceVariableWriteNode).select{|x|x.name.to_s=="@"+name}
          raise unless writes.one?
          rhs=writes.first.value.slice
          phase=case rhs
          when "description"
            raise unless ctor.first.parameters.optionals.any?{|x|x.name==:description && Prism::NilNode===x.value}
            "optional"
          when "url","name","path_prefix","code.to_sym",
               "Array(hosts).map { |host| normalize_host(host) }",
               "(attributes || PERMITTED_ATTRIBUTES) & PERMITTED_ATTRIBUTES"
            "required"
          else raise rhs
          end
        end
        rows<<{owner:,name:,type:,nullable:,phase:,rhs:,path:,line:n.location.start_line}
      end
    end
    false
  end
  [path,Digest::SHA256.hexdigest(src)]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
p rows.map{|x|x[:phase]}.tally
File.write(out,JSON.generate(rows))
