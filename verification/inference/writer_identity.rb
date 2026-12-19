# frozen_string_literal: true
require_relative "memo_scope"

module WriterIdentity
  module_function
  REV = "439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7"
  API = "13a17a538f63cfcdad70377fa448a7a86ef5e97b81e325ca1644c6be69710894"
  def collect(stmts,outer="",&block)
    return unless Prism::StatementsNode === stmts
    stmts.body.each do |node|
      next unless Prism::ModuleNode === node || Prism::ClassNode === node
      name = node.constant_path.slice
      next if !outer.empty? && name.include?("::")
      owner = [outer,name.delete_prefix("::")].reject(&:empty?).join("::")
      collect(node.body,owner,&block)
      next unless Prism::StatementsNode === node.body
      node.body.body.grep(Prism::CallNode).each do |call|
        next unless !call.receiver && %i[mattr_accessor cattr_accessor mattr_writer cattr_writer].include?(call.name)
        args = call.arguments&.arguments.to_a.dup
        options = Prism::KeywordHashNode === args.last ? args.pop.elements : []
        next unless options.all? { |o| Prism::AssocNode === o && Prism::SymbolNode === o.key && o.key.unescaped=="default" }
        next unless args.size==1 && Prism::SymbolNode === args.first
        writer = args.first.unescaped+"="
        next if node.body.body.grep(Prism::DefNode).any? { _1.name.to_s==writer }
        yield owner,writer,call
      end
    end
  end
  def transform(text,owner,name,single)
    heads = text.scan(/^(?:class|module|interface) ::[\w:]+.*$/)
    return unless heads.first&.match?(/^(?:module|class) ::#{Regexp.escape(owner)}(?: |$)/)
    scope = text.split(/^end$/,2).first
    reader = Regexp.escape(name.delete_suffix("="))
    return if scope.lines.any? { |line| line.match?(/def (?:self\.)?#{reader}:/) && !line.chomp.end_with?("-> untyped") }
    prefix = "  def #{single ? 'self.' : ''}#{name}: "
    old = prefix+"(untyped val) ?{ (?) -> untyped } -> untyped"
    return unless scope.lines.count { _1.start_with?(prefix) }==1 && scope.lines.map(&:chomp).include?(old)
    return if scope.match?(/^#{Regexp.escape(old)}\n +\|/)
    [old,prefix+"[Value] (Value val) ?{ (?) -> untyped } -> Value"]
  end
end

if $PROGRAM_NAME==__FILE__
  root,app,ledger,facts,api,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest==data["boot"]
  raise unless Digest::SHA256.file(api).hexdigest==WriterIdentity::API
  raise unless File.read(File.join(app,"Gemfile.lock")).include?("revision: "+WriterIdentity::REV)
  ns = JSON.parse(File.read(facts)).fetch("namespaces").group_by { _1["name"] }
  candidates = []
  data.fetch("sources").each do |path,sha|
    next unless path.end_with?(".rb")
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    next unless s.match?(/[mc]attr_(accessor|writer)/)
    tree = Prism.parse(s)
    raise path unless tree.success?
    WriterIdentity.collect(tree.value.statements) do |owner,name,call|
      candidates << [owner,name,path,call]
    end
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  candidates.group_by { _1.take(2) }.each_value do |hits|
    next unless hits.size==1
    owner,name,path,call = hits.first
    next unless ns[owner]&.size==1
    rel = owner.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
    dst = File.join(out,rel)
    src = File.exist?(dst) ? dst : File.join(root,"sig/sigfactory",rel)
    next unless File.file?(src)
    text = File.read(src)
    [false,true].each do |single|
      rows = ns[owner].first.fetch("defined_methods").select { _1["name"]==name && _1["singleton"]==single }
      next unless rows.size==1 && rows.first["parameters"]==[["req","val"]]
      old,fresh = WriterIdentity.transform(text,owner,name,single)
      next unless old
      key = [owner,single ? "singleton" : "instance",name]
      next if ENV.fetch("HOLD_WRITERS","").split(",").include?(key.join("/"))
      next if data["evidence"].any? { _1["key"]==key }
      text = text.sub(old,fresh)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,text)
      data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,
        origin:{path:,site:call.location.start_offset,macro:call.name,boot_row:rows.first,rails:WriterIdentity::REV,
          contract:WriterIdentity::API,edges:[],assumes:"standard ActiveSupport generated writer without later override; class variable assignment returns argument on normal completion. Rebuild on source, method owner or boot change. No reader constraint."}}
      p key
    end
  end
  File.write(out+".json",JSON.generate(data))
end
