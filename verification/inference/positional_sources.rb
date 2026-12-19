# frozen_string_literal: true
require_relative "aligned_exit"
module PositionalSources
  module_function
  def string?(n)
    Prism::StringNode === n || Prism::InterpolatedStringNode === n
  end

  def fixture(x,app,contracts)
    return unless Prism::CallNode === x && !x.arguments && !x.block && !x.safe_navigation?
    call = x.receiver
    return unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
    label = call.arguments.arguments.first
    return unless Prism::SymbolNode === label && /\A\w+\z/.match?(label.unescaped)
    table = call.name.to_s
    return unless /\A[a-z_]+s\z/.match?(table)
    attrs = contracts.keys.select { |o,k,n| k=="instance" && n==x.name.to_s && o.end_with?("::_Record") &&
      o.delete_suffix("::_Record").gsub("::","_").downcase+"s"==table }
    return unless attrs.one? && contracts[attrs.first][:types]==["::String"]
    rel = "test/fixtures/"+table.tr("_","/")+".yml"
    return unless File.file?(File.join(app,rel))
    files = [rel,"db/schema.rb","test/test_helper.rb"].map { File.read(File.join(app,_1)) }
    return unless files[0].lines.any? { _1.chomp==label.unescaped+":" } && files[2].lines.any? { _1.strip=="fixtures :all" }
    schema = files[1].split(/create_table "#{table}"[, ]/)[1]&.split(/^  end/)&.first
    return unless schema&.lines&.any? { _1.strip=="t.string \"#{x.name}\", null: false" }
    [:fixture,attrs.first,files.map { Digest::SHA256.hexdigest(_1) }]
  end

  def source(arg,parents,app,c,splat)
    return [:literal] if !splat && string?(arg)
    if Prism::ConstantReadNode === arg && !splat
      scope = parents.reverse.find { Prism::ClassNode === _1 || Prism::ModuleNode === _1 } or return
      writes = scope.body.body.grep(Prism::ConstantWriteNode).select { _1.name==arg.name }
      return [:constant,writes.first.location.start_offset] if writes.one? && string?(writes.first.value)
    end
    return unless Prism::LocalVariableReadNode === arg
    body = parents.reverse.find { Prism::StatementsNode === _1 } or return
    write = body.body.take_while { _1.location.end_offset<=arg.location.start_offset }.reverse.find do |n|
      n.breadth_first_search { |x| x.respond_to?(:name) && x.name==arg.name && x.type.to_s.start_with?("local_variable") && !x.type.to_s.end_with?("read_node") }
    end
    if write
      return unless Prism::LocalVariableWriteNode === write && write.name==arg.name && !splat
      v = write.value
      origin = string?(v) ? :literal : fixture(v,app,c)
      return [:assignment,write.location.start_offset,origin] if origin
      return
    end
    loop_node = parents.reverse.find { Prism::CallNode === _1 && _1.block }
    return unless loop_node && loop_node.name==:each && Prism::ArrayNode === loop_node.receiver &&
      loop_node.block.parameters&.slice=="|#{arg.name}|" && loop_node.block.body.equal?(body)
    rows = loop_node.receiver.elements
    return if rows.empty?
    if splat
      return unless rows.all? { Prism::ArrayNode === _1 }
      rows = rows.flat_map(&:elements)
    end
    [:each,loop_node.location.start_offset,rows.size] if !rows.empty? && rows.all? { string?(_1) }
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,out,*targets = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  c = AlignedExit.contracts(root)
  targets.each do |spec|
    file,method = spec.split(",")
    rel = file+".rbs"
    target = File.join(out,rel)
    sig = File.read(File.exist?(target) ? target : File.join(root,rel))
    key = [sig.lines[1].split[1].delete_prefix("::"),"instance",method]
    before = sig.lines.map(&:chomp).grep(/^  def #{method}: \(\*?untyped /).fetch(0)
    rest = before.include?("(*untyped ")
    sites = []
    sources = {}
    Dir.glob("{app,lib,db,config,test}/**/*.rb",base:app).sort.each do |path|
      src = File.read(File.join(app,path))
      next unless src.include?(method)
      sources[path] = Digest::SHA256.hexdigest(src)
      t = Prism.parse(src)
      raise unless t.success?
      visit = lambda do |n,parents|
        if Prism::CallNode === n && n.name.to_s==method
          raise if n.receiver || n.block || !n.arguments
          args = n.arguments.arguments
          args = args.take(1) unless rest
          args.each do |arg|
            splat = Prism::SplatNode === arg
            raise if splat && !rest
            proof = PositionalSources.source(splat ? arg.expression : arg,parents,app,c,splat)
            raise "#{path} #{n.location.start_line}" unless proof
            sites << [path,arg.location.start_offset,proof]
          end
        elsif Prism::SymbolNode === n && n.unescaped==method
          raise path
        end
        n.compact_child_nodes.each { visit.call(_1,parents+[n]) }
      end
      visit.call(t.value,[])
    end
    raise if sites.empty?
    after = before.sub("untyped ","::String ")
    prior = data["evidence"].select { _1["key"]==key }
    raise unless prior.empty? || (prior.one? && before.end_with?(prior.first.fetch("after")))
    data["evidence"].delete(prior.first) unless prior.empty?
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{prior:,sites:,sources:,rest:,assumes:"Closed test helper dispatch; stable constants, ordinary Array#each, no alias mutation. Fixture lookup returns persisted row with unchanged non-null attribute. Withdraw on caller, scope, fixture, schema, reader or dispatch change."}}
    p [after,sites.size]
    sig = sig.sub(before) { after }
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(out)
    File.write(target,sig)
  end
  File.write(out+".json",JSON.generate(data))
end
