# frozen_string_literal: true
require_relative "aligned_exit"
module VariadicJoin
  module_function
  def collect(src,selector,pairs)
    tree = Prism.parse(src)
    return unless tree.success? && pairs.map(&:first).uniq.size == pairs.size
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    q = [tree.value]
    q.each { q.concat(_1.compact_child_nodes) }
    return if q.grep(Prism::SymbolNode).any? { _1.unescaped == selector }
    defs = q.grep(Prism::DefNode).select { _1.name.to_s == selector }
    return unless defs.one? && mod.body.body.include?(defs.first)
    fn = defs.first
    rest = fn.parameters&.rest
    return unless rest&.name && !fn.receiver && fn.parameters.compact_child_nodes == [rest]
    index = AlignedExit.index(pairs)
    frames = []
    q.grep(Prism::CallNode).each do |call|
      next unless call.name.to_s == selector
      return if call.receiver || call.block || !call.arguments
      site = [call.location.start_offset,call.location.end_offset,selector]
      _,a,b = pairs.find { _1.first == site }
      return unless [a,b].all? { |v| v && v["kind"] == "typed" && v["method_decls"] == ["::#{owner}##{selector}"] }
      args = call.arguments.arguments.map do |arg|
        span = [arg.location.start_offset,arg.location.end_offset]
        if Prism::StringNode === arg
          {span:,types:["::String"]}
        else
          decl,type = AlignedExit.lookup(arg,index)
          return unless decl && type.match?(/\A(?:::([A-Z]\w*)|\(::[A-Z]\w* \| nil\))\z/)
          {span:,dispatch:AlignedExit.key(decl),types:type.delete("()").split(" | ")}
        end
      end
      frames << {site:,args:}
    end
    return if frames.empty?
    [owner,rest.name.to_s,frames,fn]
  end
end

if $PROGRAM_NAME == __FILE__
  app,dir,ledger,aligned,path,selector,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(src) == sha
    raise file if file != path && src.include?(selector)
    [file,src]
  end
  rows = JSON.parse(File.read(aligned)).select { _1["path"] == path }
  raise unless rows.one? && rows.first["sha"] == data["sources"].fetch(path)
  owner,x,frames,fn = VariadicJoin.collect(texts.fetch(path),selector,rows.first.fetch("pairs"))
  raise "open" unless frames
  args = frames.flat_map { _1[:args] }
  contracts = AlignedExit.contracts(dir)
  edges = args.select { _1[:dispatch] }
  edges.each do |e|
    c = contracts.fetch(e[:dispatch])
    raise unless c[:types].uniq == [e[:types].first + (e[:types].include?("nil") ? "?" : "")]
    e[:contract] = c
  end
  types = args.flat_map { _1[:types] }.uniq
  raise unless types.size > 1
  key = [owner,"instance",selector]
  raise if data["evidence"].any? { _1["key"] == key }
  sig = File.read(File.join(dir,rel))
  old = "  private def #{selector}: (*untyped #{x}) ?{ (?) -> untyped } -> untyped"
  raise unless sig.include?("module ::#{owner} ") && sig.lines.map(&:chomp).count(old) == 1
  fresh = old.sub("*untyped","*(#{types.join(' | ')})")
  db = File.read(File.join(app,"config/database.yml"))
  raise unless db.lines.grep(/adapter:/).map(&:strip) == ["adapter: sqlite3"]
  raise unless Prism::StatementsNode === fn.body && fn.body.body.size == 2 &&
    fn.body.body.first.slice == "self.class.connection.execute self.class.sanitize_sql(#{x})" &&
    fn.body.body.last.slice == "self.class.connection.raw_connection.changes.nonzero?"
  fresh = fresh.delete_suffix("untyped")+"::Integer?"
  data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,edges:,frames:,config:Digest::SHA256.hexdigest(db),
    axiom:"standard sqlite3 changes is Integer, nonzero? returns Integer or nil.",
    assumes:"closed private calls, ordinary dispatch and actual sqlite3 connection. Revoke on source, adapter, receiver, producer or external entry change."}}
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig.sub(old,fresh))
  File.write(out+".json",JSON.generate(data))
  p [fresh,frames.map { _1[:args].size }]
end
