# frozen_string_literal: true
require_relative "record_rest"
require "rbs"
require "json"
require "fileutils"

module RestEntry
  module_function
  def fixture(n,table)
    Prism::CallNode === n && !n.receiver && !n.block && n.name.to_s==table &&
      n.arguments&.arguments&.one? && Prism::SymbolNode === n.arguments.arguments.first
  end

  def test_call(call,table,keyword)
    return unless fixture(call.receiver,table) && !call.block && !call.safe_navigation?
    first,options,*extra = call.arguments&.arguments
    return unless extra.empty? && Prism::IntegerNode === first
    return :default unless options
    return unless Prism::KeywordHashNode === options && options.elements.one?
    pair = options.elements.first
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key && pair.key.unescaped==keyword
    return unless Prism::ArrayNode === pair.value && pair.value.elements.all? { fixture(_1,table) }
    :fixtures
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,controller,secondary,concern,parent,table,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data["sources"].to_h do |path,sha|
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src)==sha
    [path,src]
  end
  cls,other,mod,owner = [controller,secondary,concern,parent].map do |path|
    tree = Prism.parse(texts.fetch(path))
    raise unless tree.success? && tree.value.statements.body.one?
    tree.value.statements.body.first
  end
  methods = cls.body.body.grep(Prism::DefNode)
  action = methods.find { |f| Prism::StatementsNode === f.body && Prism::MultiWriteNode === f.body.body.first } or raise
  read = action.body.body.first.value
  getter = methods.find { _1.name==read.name } or raise
  expr = getter.body.body.first
  raise unless getter.body.body.one? && !getter.parameters && expr.slice.match?(/\A@\w+\.#{Regexp.escape(table)}\.find\(Array\(params\[:\w+\]\)\)\z/)
  raise unless texts.fetch("db/schema.rb").match?(/^  create_table "#{Regexp.escape(table)}", force: :cascade do /)
  raise unless owner.body.body.any? { _1.slice.match?(/\Ahas_many :#{Regexp.escape(table)}(?:, dependent: :destroy)?\z/) }
  host = owner.constant_path.slice
  rel = parent.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
  assoc = File.read(File.join(root,rel)).lines.grep(/^  def #{Regexp.escape(table)}: \(\) -> /)
  raise unless assoc.one?
  model = assoc.first[/-> (::[\w:]+)::ActiveRecord_Associations_CollectionProxy$/,1] or raise
  ivar = expr.receiver.receiver.slice
  setup = data["evidence"].select { |e| cls.body.body.any? { |n| n.slice=="include #{e["key"].first}" } && e["key"].last=="set_"+ivar.delete_prefix("@") }
  raise unless setup.one? && setup.first["after"].end_with?("(::Array[::#{host}] | ::#{host})")
  scalar = action.body.body.last.arguments.arguments.first
  pos = methods.find { _1.name==scalar.name && !_1.parameters } or raise
  raise unless pos.body.slice.match?(/\Aparams\[:\w+\]\.to_i\z/) && scalar.slice==pos.name.to_s
  base = {boot:data["boot"],method:getter.name,source:Digest::SHA256.hexdigest(getter.slice),record:model,type:"::Array[#{model}]"}
  split = RecordRest.split(action,base,{boot:data["boot"],hold:[],target:[base[:method],base[:source]],
    caller:Digest::SHA256.hexdigest(action.slice),range:[read.location.start_offset,read.location.end_offset]}) or raise
  name = split[:method].to_s
  kw = split[:keyword]
  fn = mod.body.body.grep(Prism::DefNode).find { _1.name.to_s==name } or raise
  args = fn.parameters
  raise unless args.requireds.one? && args.keywords.one? && args.keywords.first.name.to_s==kw && args.keywords.first.value.slice=="[]"
  default_path = other.body.body.grep(Prism::DefNode).find do |f|
    f.body&.slice&.match?(/\Aif (\w+) = params\[:\w+\]&\.to_i\s+\w+\.#{Regexp.escape(name)} \1\s+end\z/)
  end or raise
  sites = []
  texts.each do |path,src|
    next unless src.include?(name)
    tree = Prism.parse(src)
    raise path unless path.end_with?(".rb") && tree.success?
    tree.value.breadth_first_search do |n|
      if Prism::CallNode === n && n.name.to_s==name
        range = [n.location.start_offset,n.location.end_offset]
        rule = if path==controller && range==split[:site]
          :rest
        elsif path==secondary && range.first>default_path.location.start_offset && range.last<default_path.location.end_offset
          :default
        elsif path.start_with?("test/")
          RestEntry.test_call(n,table,kw)
        end
        raise path unless rule
        sites << [path,range,rule]
      elsif Prism::SymbolNode === n && n.unescaped==name
        raise path
      end
      false
    end
  end
  raise unless sites.count { _1.last==:rest }==1 && sites.any? { _1.first==secondary }
  proof = {sites:,split:,setup:setup.first["key"],host:,model:,table:,schema:data["sources"]["db/schema.rb"],
    assumes:"normal request values to_i or raise; no custom conversions. Standard scalar PK, ordinary proxy without explicit inverse, closed hosts, fixtures and macro callers, no reflective entry or array mutation. Empty result leaves nil head, no normal send on nil. Withdraw on source, adapter, lookup, entry or association change."}
  raise if File.exist?(out)
  [[controller,cls],[concern,mod]].each do |path,node|
    rel = path.sub(%r{\Aapp/[^/]+/(?:concerns/)?},"").sub(/\.rb$/,".rbs")
    sig = File.read(File.join(root,rel))
    edit = lambda do |method,from,to|
      key = [node.constant_path.slice,"instance",method.to_s]
      before = sig.lines.map(&:chomp).grep(/^  (private )?def #{Regexp.escape(method.to_s)}: /)
      raise unless before.one? && before.first.include?(from)
      before = before.first
      after = before.sub(from,to)
      sig = sig.sub(before) { after }
      entry = data["evidence"].find { _1["key"]==key }
      if entry
        raise unless before.end_with?(entry["after"])
        entry["origin"]["rest_entry"] = proof
        entry["after"] = entry["after"].sub(from,to)
      else
        data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,"origin"=>{"rest_entry"=>proof}}
      end
      puts after
    end
    if node==cls
      edit.call(pos.name,"} -> untyped","} -> ::Integer")
      edit.call(getter.name,"} -> untyped","} -> #{base[:type]}") if ENV["PROJECT_ARRAY"]=="1"
    else
      param = args.requireds.first.name
      edit.call(name,"(untyped #{param}, ?#{kw}: untyped)","(::Integer #{param}, ?#{kw}: #{base[:type]})")
    end
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
