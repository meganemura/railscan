# frozen_string_literal: true
require_relative "aligned_exit"
module PartialReceiver
  module_function
  def direct(text,name,local)
    m = /\A<%=\s*(.*?)\s*%>\z/.match(text.strip) or return
    tree = Prism.parse(m[1].delete_suffix(" do"))
    return unless tree.success? && tree.value.statements.body.one?
    n = tree.value.statements.body.first
    return unless Prism::CallNode === n && !n.receiver && n.name.to_s==name && !n.block
    arg = n.arguments&.arguments&.first
    arg && arg.slice==local
  end

  def render(text,part,local)
    m = /\A<%=\s*(.*?)\s*%>\z/.match(text.strip) or return
    t = Prism.parse(m[1])
    return unless t.success? && t.value.statements.body.one?
    n = t.value.statements.body.first
    return unless Prism::CallNode === n && n.name==:render && !n.receiver && !n.block && n.arguments&.arguments&.size==2
    path,kw = n.arguments.arguments
    return unless Prism::StringNode === path && path.unescaped==part && Prism::KeywordHashNode === kw
    return unless kw.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
    pairs = kw.elements.select { _1.key.unescaped==local }
    pairs.one? && pairs.first.value.slice=="@"+local
  end

  def normal_type(result,selector)
    m = /\A(::\w+(?:::\w+)*) \| ::Array\[\1\]\z/.match(result) or return
    return if Array.public_instance_methods.include?(selector.to_sym)
    m[1]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,boot,modfile,basefile,loader,guard,local,out,*specs = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(boot).hexdigest==data["boot"]
  ns = JSON.parse(File.read(boot))["namespaces"].to_h { [_1["name"],_1] }
  paths = Dir.glob("{app,test,config,db,lib}/**/*.{erb,rb,builder,jbuilder,haml,slim}",base:app).sort
  texts = paths.to_h { [_1,File.read(File.join(app,_1))] }
  concern = "app/controllers/concerns/#{modfile}.rb"
  controller = "app/controllers/#{basefile}.rb"
  mod,base = [concern,controller].map do |p|
    raise unless Digest::SHA256.hexdigest(texts.fetch(p))==data["sources"][p]
    Prism.parse(texts[p]).value.statements.body.first
  end
  owner = mod.constant_path.slice
  base_name = base.constant_path.slice
  raise unless ns[base_name]["includes"].include?(owner)
  actions = texts[concern][/before_action :#{loader}, :#{guard}, only: %i\[([^\]]+)\]/,1].split
  defs = mod.body.body.grep(Prism::DefNode)
  load_fn,guard_fn = [loader,guard].map { |name| defs.find { _1.name.to_s==name } }
  raise unless load_fn.body.body.one? && load_fn.body.body.first.name.to_s=="@"+local
  check = guard_fn.body.body.first
  raise unless guard_fn.body.body.one? && Prism::CallNode === check && check.name==:instance_variable_set
  read = check.arguments.arguments.last
  raise unless Prism::CallNode === read && !read.safe_navigation? && read.receiver.slice=="@"+local
  c = AlignedExit.contracts(root)
  result = c.fetch([owner,"instance",loader])[:types]
  raise unless result.one?
  type = PartialReceiver.normal_type(result.first,read.name) or raise
  specs.each do |spec|
    file,name = spec.split(",")
    target = File.join(out,file+".rbs")
    sig = File.read(File.exist?(target) ? target : File.join(root,file+".rbs"))
    key = [sig.lines[1].split[1].delete_prefix("::"),"instance",name]
    refs = []
    sources = {}
    [controller,concern,"app/helpers/#{file}.rb"].each { |p| sources[p]=Digest::SHA256.hexdigest(texts.fetch(p)) }
    texts.each do |p,s|
      next unless s.include?(name)
      next if p=="app/helpers/#{file}.rb" && s.scan(name).one?
      raise p unless p.start_with?("app/views/") && p.include?("/_") && p.end_with?(".html.erb")
      sources[p] = Digest::SHA256.hexdigest(s)
      part = p.delete_prefix("app/views/").delete_suffix(".html.erb").sub("/_","/")
      lines = s.lines.select { _1.include?(name) }
      raise p unless lines.all? { PartialReceiver.direct(_1,name,local) }
      raise p if s.match?(/\b#{local}\s*=(?!=)|\|[^|]*\b#{local}\b[^|]*\|/)
      callers = texts.select { |_,v| v.include?(part) }
      raise if callers.empty?
      callers.each do |q,v|
        folder,action = q.delete_prefix("app/views/").delete_suffix(".html.erb").split("/")
        raise q unless actions.include?(action) && q=="app/views/#{folder}/#{action}.html.erb"
        cls = folder.split("_").map(&:capitalize).join+"Controller"
        raise q unless cls==base_name || ns.dig(cls,"superclass")==base_name
        ctrl = "app/controllers/#{folder}_controller.rb"
        sources[ctrl] = Digest::SHA256.hexdigest(texts.fetch(ctrl))
        raise q if texts[ctrl].include?("skip_before_action") || v.match?(/@#{local}\s*=(?!=)/)
        calls = v.lines.select { _1.include?(part) }
        raise q unless calls.all? { PartialReceiver.render(_1,part,local) }
        sources[q] = Digest::SHA256.hexdigest(v)
        refs << [p,q,cls,action]
      end
    end
    raise if refs.empty?
    before = sig.lines.map(&:chomp).grep(/^  def #{name}: \(untyped #{local}\b/).fetch(0)
    after = before.sub("(untyped ","(#{type} ")
    prior = data["evidence"].select { _1["key"]==key }
    raise unless prior.one? && before.end_with?(prior.first["after"])
    data["evidence"].delete(prior.first)
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{prior:,sources:,refs:,owner:,loader:,guard:,result:,selector:read.name,
        assumes:"Standard inherited callbacks on successful actions, no override, dynamic render, extra entry, local rebinding or intervening writes. Dynamic field distinct from input. Array lacks selector. Revoke on template set, route, callback order, receiver or source change."}}
    puts [name,type,refs.size].inspect
    sig = sig.sub(before) { after }
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(out)
    File.write(target,sig)
  end
  File.write(out+".json",JSON.generate(data))
end
