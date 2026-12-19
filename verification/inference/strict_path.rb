# frozen_string_literal: true
require_relative "aligned_exit"

module StrictPath
  module_function

  def prove(src,offset,owner,column)
    tree = Prism.parse(src)
    return unless tree.success?
    scopes = tree.value.statements.body.grep(Prism::ModuleNode)
    return unless scopes.one?
    defs = scopes.first.body.body.grep(Prism::DefNode).reject(&:receiver)
    defs.each do |fn|
      body = fn.body
      body = body.statements if Prism::BeginNode === body
      next unless Prism::StatementsNode === body
      branch = body.body.first
      next unless Prism::UnlessNode === branch
      test = branch.predicate
      next unless Prism::CallNode === test && test.receiver&.slice=="Rails.cache" && test.name==:exist? &&
        !test.block && test.arguments&.arguments&.one?
      key = test.arguments.arguments.first
      next unless Prism::CallNode === key && key.slice==key.name.to_s
      helpers = defs.select { _1.name==key.name }
      next unless helpers.one? && !helpers.first.parameters
      helper = helpers.first.body
      next unless Prism::StatementsNode === helper && helper.body.one?
      value = helper.body.first
      next unless Prism::InterpolatedStringNode === value
      parts = value.parts.reject { Prism::StringNode === _1 }
      next unless parts.one? && Prism::EmbeddedStatementsNode === parts.first
      expr = parts.first.statements
      next unless expr.body.one? && expr.body.first.slice=="Digest::SHA256.hexdigest(#{column})"
      first = branch.statements.body.first
      next unless Prism::CallNode === first && !first.receiver && first.arguments&.arguments&.one?
      kwargs = first.arguments.arguments.first
      next unless Prism::KeywordHashNode === kwargs
      splat = kwargs.elements.first
      next unless Prism::AssocSplatNode === splat && Prism::CallNode === splat.value
      ctor = splat.value.receiver
      next unless Prism::CallNode === ctor && ctor.location.start_offset==offset &&
        ctor.slice=="#{owner}.new(#{column})"
      return [fn.name,key.name,expr.slice,expr.location.start_offset,offset]
    end
    nil
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,aligned,file,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  sig = File.read(File.join(root,file+".rbs"))
  owner = sig.lines[1].split[1].delete_prefix("::")
  init = [owner,"instance","initialize"]
  prior = data["evidence"].select { _1["key"]==init }
  raise unless prior.one?
  o = prior.first["origin"]
  raise unless o["type"]=="::String?" && !o["edges"].empty?
  rows = JSON.parse(File.read(aligned)).to_h { |r| [r["path"],r] }
  paths = o["edges"].map do |path,sha,offset,pair,_|
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src)==sha && rows.dig(path,"sha")==sha
    column = pair.first.split("#").last
    proof = StrictPath.prove(src,offset,owner,column) or raise
    index = AlignedExit.index(rows.fetch(path)["pairs"])
    reads = index.select { |(start,_,name),v| name==column && start.between?(proof[3],proof[3]+proof[2].bytesize) && v==pair }
    raise unless reads.one?
    [path,sha,proof,reads.to_a]
  end
  field = o.fetch("field")
  origin = {prior:,paths:,assumes:"Inherited closed construction. Standard Digest rejects nil. Stable AR reader; no mutation by cache, callbacks, instrumentation or concurrent writes between reads. Revoke on path, alias, effects, dispatch or contract changes."}
  data["evidence"].delete(prior.first)
  ["initialize",field].each do |name|
    before = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(name)}: /).fetch(0)
    after = name=="initialize" ? before.sub("(::String? ","(::String ") : before.sub(/ -> untyped$/," -> ::String")
    raise if before==after
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>[owner,"instance",name],"boot"=>data["boot"],"before"=>before,"after"=>after,"origin"=>origin}
  end
  sig = sig.sub("  @#{field}: ::String?\n","  @#{field}: ::String\n")
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file+".rbs"),sig)
  File.write(out+".json",JSON.generate(data))
end
