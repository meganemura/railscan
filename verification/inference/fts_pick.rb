# frozen_string_literal: true
require_relative "aligned_exit"

module FtsPick
  module_function

  def nodes(root)
    q = [root]
    q.each { q.concat(_1.compact_child_nodes) }
    q
  end

  def column(expr,schema)
    return unless Prism::CallNode === expr && expr.name==:pick && expr.receiver && !expr.block
    args = expr.arguments&.arguments
    return unless args&.one?
    sql = args.first
    return unless Prism::CallNode === sql && sql.receiver&.slice=="Arel" && sql.name==:sql &&
      !sql.block && sql.arguments&.arguments&.one?
    lit = sql.arguments.arguments.first
    return unless Prism::StringNode === lit
    m = lit.unescaped.match(/\Ahighlight\((\w+),\s*(\d+),\s*'[^']*',\s*'[^']*'\)\z/i)
    return unless m
    tables = schema.scan(/^\s*create_virtual_table "#{Regexp.escape(m[1])}", "fts5", \[([^\]]+)\]/)
    return unless tables.one?
    cols = tables.first.first.split(",").map(&:strip).take_while { _1.match?(/\A"\w+"\z/) }
    [lit.unescaped,cols[m[2].to_i]] if cols[m[2].to_i]
  end

  def route(fn,schema)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    branch = fn.body.body.first
    return unless Prism::IfNode === branch && branch.subsequent&.statements&.slice=="[]" &&
      branch.statements&.body&.size==2
    write,test = branch.statements.body
    return unless Prism::LocalVariableWriteNode === write && Prism::IfNode === test
    evidence = column(write.value,schema) or return
    return unless Prism::LocalVariableReadNode === test.predicate && test.predicate.name==write.name &&
      test.subsequent&.statements&.slice=="[]" && test.statements&.body&.one?
    call = test.statements.body.first
    return unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
    arg = call.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.name==write.name
    return if nodes(fn).any? { %i[return_node break_node yield_node rescue_node block_node].include?(_1.type) }
    [call,evidence]
  end

  def capture(fn)
    return unless fn.parameters&.compact_child_nodes&.one? && fn.parameters.requireds.one? &&
      Prism::StatementsNode === fn.body && fn.body.body.size==2
    arg = fn.parameters.requireds.first.name.to_s
    a,b = fn.body.body
    return unless Prism::LocalVariableWriteNode === a && b.slice=="#{a.name}.sort_by(&:length).reverse"
    # Exactly one mandatory capture. Optional groups can contribute nil.
    return unless a.value.slice.match?(%r{\A#{Regexp.escape(arg)}\.scan\(/<[a-z]+>\(\.\*\?\)<\\/[a-z]+>/\)\.flatten\.uniq\z})
    arg
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,path,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data["sources"].to_h do |file,sha|
    text = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(text)==sha
    [file,text]
  end
  config = File.read(File.join(app,"config/database.yml"))
  raise unless config.scan(/^\s*adapter: (\S+)/).flatten.uniq==["sqlite3"]
  tree = Prism.parse(texts.fetch(path))
  raise unless tree.success?
  mod = tree.value.statements.body.first
  owner = mod.constant_path.slice
  fns = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
  routes = fns.filter_map { |fn| r=FtsPick.route(fn,texts.fetch("db/schema.rb")); [fn,*r] if r }
  raise unless routes.one?
  outer,site,sql = routes.first
  targets = fns.select { _1.name==site.name }
  raise unless targets.one?
  inner = targets.first
  arg = FtsPick.capture(inner) or raise
  texts.each do |file,text|
    next unless text.include?(site.name.to_s)
    t = Prism.parse(text)
    raise file unless file.end_with?(".rb") && t.success?
    FtsPick.nodes(t.value).grep(Prism::CallNode).each do |n|
      next unless n.name==site.name
      raise file unless file==path && site.location.start_offset==n.location.start_offset
    end
  end
  sig = File.read(File.join(dir,rel))
  raise unless sig.include?("module ::#{owner} ")
  [inner,outer].each do |fn|
    key = [owner,"instance",fn.name.to_s]
    rows = sig.lines.map(&:chomp).grep(/^  (?:private )?def #{Regexp.escape(key.last)}: .* -> untyped$/)
    raise unless rows.one? && data["evidence"].none? { _1["key"]==key }
    old = rows.first
    fresh = old.delete_suffix("untyped")+"::Array[::String]"
    if fn==inner
      raise unless old.start_with?("  private def #{fn.name}: (untyped #{arg})")
      fresh = fresh.sub("(untyped ","(::String ") if ENV["PROJECT_INPUT"]=="1"
    end
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>old,"after"=>fresh,
      "origin"=>{path:,sql:,conditional_input:"::String",projected_input:ENV["PROJECT_INPUT"]=="1",site:site.location.start_offset,adapter:Digest::SHA256.hexdigest(config),
        schema:data["sources"]["db/schema.rb"],caller:outer.name,callee:inner.name,
        assumes:"SQLite FTS5 highlight text or NULL; unloaded standard AR single expression pick with no custom cast; truthy guard; only recorded private entry; mandatory capture and empty alternatives. Revoke on adapter, caller, binding, query, capture or dispatch changes."}}
    sig = sig.sub(old,fresh)
    puts fresh
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
