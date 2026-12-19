require "json"
require "digest"
require "prism"
require "fileutils"
require "rbs"

root,saved,prior,ledger,out=ARGV
raise if File.exist?(out)
proof=JSON.parse(File.read(ledger))
boot="#{saved}/full/facts.json"
raise unless Digest::SHA256.file(boot).hexdigest==proof["boot"]
facts=JSON.parse(File.read(boot))
ns=facts["namespaces"].to_h { [_1["name"],_1] }
sites=proof["rows"].select { _1["site"].last=="perform_later" && _1["hold"].empty? &&
  _1["candidates"]==["::ActiveJob::Enqueuing::ClassMethods#perform_later"] }
edits=[]
sites.group_by { _1["site"].first }.each do |path,calls|
  sha=Digest::SHA256.file("#{root}/#{path}").hexdigest
  raise unless facts.dig("inputs","files",path)==sha
  tree=Prism.parse_file("#{root}/#{path}")
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
    owner=klass.constant_path.slice
    next unless facts["models"].any? { _1["name"]==owner && _1["path"]==path }
    klass.body.body.grep(Prism::DefNode).each do |fn|
      next if fn.receiver || !(Prism::StatementsNode===fn.body)
      name=fn.name.to_s
      next unless proof["methods"].any? { _1["key"]==["::#{owner}",false,name] && !_1["result"] }
      tail=fn.body.body.last
      guarded=Prism::IfNode===tail || Prism::UnlessNode===tail
      if guarded
        next if (tail.respond_to?(:subsequent) ? tail.subsequent : tail.else_clause) || tail.statements.body.size!=1
        tail=tail.statements.body.first
      end
      next unless Prism::CallNode===tail && tail.name==:perform_later && !tail.block && !tail.safe_navigation? &&
        Prism::ConstantReadNode===tail.receiver && tail.arguments&.slice=="self"
      exits=[]
      unsupported=fn.breadth_first_search do |n|
        exits << n.location.start_offset if Prism::ReturnNode===n
        (Prism::ReturnNode===n && n.arguments) || [Prism::EnsureNode,Prism::RescueNode,Prism::YieldNode,Prism::RescueModifierNode].any? { _1===n }
      end
      next if unsupported
      job=tail.receiver.slice
      chain=[]
      cursor=job
      while ns[cursor] && !chain.include?(cursor) && cursor!="ActiveJob::Base"
        chain << cursor
        cursor=ns[cursor]["superclass"]
      end
      next unless cursor=="ActiveJob::Base"
      match=calls.select do |c|
        _,digest,start,finish=c["site"]
        digest==sha && [nil,"::#{owner}"].include?(c["context"]) && c["receiver"]=="singleton(::#{job})" &&
          [start["line"],start["column"],finish["line"],finish["column"]]==
          [tail.location.start_line,tail.location.start_column,tail.location.end_line,tail.location.end_column]
      end
      next unless match.one?
      deps=match.first["dependencies"]+chain.map { "hierarchy:singleton(::#{_1})" }+["contract:ActiveJob.perform_later","constant:#{job}"]
      next if deps.include?(ENV["REVOKE"])
      type="(::#{job} | false#{' | nil' if guarded || exits.any?})"
      edits << {owner:,name:,path:,byte:fn.name_loc.start_offset,site:match.first["site"],type:,guarded:,exits:,chain:,deps:deps.uniq}
    end
  end
end
FileUtils.cp_r(prior,out)
seen=[]
Dir.glob("**/*.rbs",base:prior).each do |file|
  src=File.read("#{prior}/#{file}")
  next unless edits.any? { src.include?("def #{_1[:name]}:") }
  changes=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.kind==:instance
      items=edits.select { decl.name.to_s=="::#{_1[:owner]}" && m.name.to_s==_1[:name] }
      next if items.empty?
      raise unless items.one? && m.overloads.one? && !seen.include?(items.first)
      ret=m.overloads.first.method_type.type.return_type
      raise unless ret.to_s=="untyped"
      changes << [ret.location.start_pos,items.first[:type]]
      seen << items.first
    end
  end
  changes.sort.reverse_each { |i,t| src[i,7]=t }
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{file}",src)
end
raise unless seen.size==edits.size
File.write(out+".json",JSON.pretty_generate({boot:proof["boot"],verified:false,edits:,
  assumptions:["exact standard ActiveJob enqueue and callbacks return job instance or false on normal exit","stable lexical constants, no hidden overrides, no nonlocal dynamic exits","guards may skip enqueue and exceptions escape"]}))
p edits.map { _1.values_at(:owner,:name,:type) }
