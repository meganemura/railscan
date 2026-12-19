# frozen_string_literal: true
require_relative "uniform_exit"
require_relative "exit_slice"
require "rbs"
require "fileutils"

module AlignedExit
  module_function

  def contracts(sigroot)
    contracts = {}
    Dir["#{sigroot}/**/*.rbs"].each do |file|
      src = File.read(file)
      RBS::Parser.parse_signature(src).last.each do |decl|
        next unless decl.respond_to?(:members) && decl.respond_to?(:name)
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          k = [decl.name.to_s.delete_prefix("::"),m.kind.to_s,m.name.to_s]
          entry = contracts[k] ||= {types:[],sources:[]}
          entry[:types] << "unknown" if m.overloading?
          entry[:types].concat(m.overloads.map { _1.method_type.type.return_type.to_s })
          entry[:sources] << Digest::SHA256.hexdigest(m.location.source)
        end
      end
    end
    contracts
  end

  def index(pairs)
    pairs.filter_map do |key,x,y|
      cols = %w[kind method_decls return_type]
      next unless key.size == 3 && x.values_at(*cols) == y.values_at(*cols) && x["kind"] == "typed"
      decls = x["method_decls"]
      next unless decls&.one? && x["return_type"] && !x["return_type"].include?("untyped")
      [key,[decls.first,x["return_type"]]]
    end.to_h
  end

  def lookup(node,calls)
    return unless Prism::CallNode === node && !node.safe_navigation? && !node.block && !node.attribute_write?
    calls[[node.location.start_offset,node.location.end_offset,node.name.to_s]]
  end

  def key(decl)
    owner,kind,name = decl.delete_prefix("::").partition(/[.#]/)
    [owner,kind == "." ? "singleton" : "instance",name]
  end

  def witness(node,calls,contracts)
    decl,type = lookup(node,calls)
    return unless decl
    if decl == "::Kernel#raise" && type == "bot" && !node.receiver
      return {decl:,type:,rule:"Kernel raise has no normal exit"}
    end
    if decl == "::ERB::Util#html_escape" && type == "::String" && node.receiver&.slice == "ERB::Util"
      return {decl:,type:,rule:"standard ERB escaping yields a String on normal completion"}
    end
    target = key(decl)
    contract = contracts[target] or return
    allowed = [type]
    if (m = /\A\((::[A-Z]\w*(?:::[A-Z]\w*)*) \| nil\)\z/.match(type))
      allowed.concat(["#{m[1]}?", "#{m[1]} | nil"])
    end
    return unless contract[:types].uniq.one? && allowed.include?(contract[:types].first)
    if node.name == :create! && !node.receiver && node.arguments&.arguments&.one?
      kw = node.arguments.arguments.first
      return unless Prism::KeywordHashNode === kw && kw.elements.all? { Prism::AssocNode === _1 }
      return unless target[1] == "singleton" && type == "::"+target.first
      rule = "standard model creation from a single keyword hash, never batch"
    elsif !node.arguments && !node.receiver && target[1] == "instance"
      rule = "zero argument reader"
    elsif node.receiver && node.receiver.slice == target.first && target[1] == "singleton" && type == "bool"
      rule = "class predicate with one effective result"
    else
      return
    end
    {decl:,type:,contract:,rule:,dependency:target}
  end

  def derive(fn,calls,contracts)
    leaves = UniformExit.paths(fn) or return
    rows = leaves.map do |n|
      if (lit = ExitSlice.literal(n))
        {type:lit}
      else
        witness(n,calls,contracts) or return
      end
    end
    return unless rows.any? { _1[:decl] }
    types = rows.map { _1[:type] }.uniq - ["bot"]
    return if types.empty?
    types = ["bool"] if types.include?("bool") && (types - %w[true false bool]).empty?
    return unless types.one?
    [types.first,rows]
  end
end

if $PROGRAM_NAME == __FILE__
  root,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  contracts = AlignedExit.contracts(sigroot = File.join(root,"sig/sigfactory"))
  JSON.parse(File.read(aligned)).each do |row|
    path = row["path"]
    next unless path.start_with?("app/models/")
    rel = path.delete_prefix("app/models/").delete_prefix("concerns/").sub(/\.rb$/,".rbs")
    file = File.join(sigroot,rel)
    next unless File.file?(file)
    src = File.read(File.join(root,path))
    raise path unless data["sources"][path] == row["sha"] && Digest::SHA256.hexdigest(src) == row["sha"]
    calls = AlignedExit.index(row["pairs"])
    text = File.read(file)
    tree = Prism.parse(src)
    raise path unless tree.success?
    tree.value.statements.body.each do |cls|
      next unless (Prism::ClassNode === cls || Prism::ModuleNode === cls) && Prism::StatementsNode === cls.body
      owner = cls.constant_path.slice.delete_prefix("::")
      next unless text.match?(/^(class|module) ::#{Regexp.escape(owner)}(?: |$)/)
      cls.body.body.each do |member|
        single = Prism::SingletonClassNode === member && Prism::SelfNode === member.expression
        methods = single && Prism::StatementsNode === member.body ? member.body.body : [member]
        methods.grep(Prism::DefNode).reject(&:receiver).each do |fn|
          name = fn.name.to_s
          lines = text.lines.grep(/^  (?:private )?def #{single ? 'self\.' : ''}#{Regexp.escape(name)}: .*-> untyped$/)
          next unless lines.one?
          old = lines.first.chomp
          next if text.match?(/^#{Regexp.escape(old)}\n +\|/)
          key = [owner,single ? "singleton" : "instance",name]
          next if data["evidence"].any? { _1["key"] == key }
          result,rows = AlignedExit.derive(fn,calls,contracts)
          next unless result
          fresh = old.sub(/untyped$/,result)
          text = text.sub(old,fresh)
          dst = File.join(out,rel)
          FileUtils.mkdir_p(File.dirname(dst))
          File.write(dst,text)
          edges = rows.filter_map { |r| {dispatch:r[:dependency]} if r[:dependency] && data["evidence"].any? { _1["key"] == r[:dependency] } }
          data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,
            origin:{path:,line:fn.location.start_line,rows:,edges:,alignment:Digest::SHA256.file(aligned).hexdigest,
              assumes:"complete runtime dispatch, supported argument domain and normal exits, no redefinition"}}
          p [key,result]
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
