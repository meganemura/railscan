# frozen_string_literal: true
require "digest"
require "fileutils"
require "json"
require "prism"
require "rbs"

module NumericConstants
  module_function
  def index(texts)
    writes = Hash.new { |h,k| h[k]=[] }
    texts.each do |path,src|
      next unless path.end_with?(".rb")
      tree = Prism.parse(src)
      raise path unless tree.success?
      tree.value.breadth_first_search do |n|
        if n.type.to_s.start_with?("constant_") && n.type.to_s.match?(/write|target/)
          target = n.respond_to?(:target) ? n.target : n
          writes[target.name] << [path,n.location.start_offset]
        end
        false
      end
    end
    writes
  end

  def literal(n)
    case n
    when Prism::IntegerNode then "::Integer"
    when Prism::FloatNode then "::Float"
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,boot,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(boot).hexdigest==data["boot"]
  owners = JSON.parse(File.read(boot))["namespaces"].group_by { _1["name"] }
  texts = data["sources"].to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  writes = NumericConstants.index(texts)
  proof = []
  raise if File.exist?(out)
  texts.each do |path,src|
    next unless path.start_with?("app/") && path.end_with?(".rb")
    nodes = Prism.parse(src).value.statements.body
    next unless nodes.one?
    mod = nodes.first
    next unless (Prism::ClassNode === mod || Prism::ModuleNode === mod) && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice.delete_prefix("::")
    next unless owners[owner]&.one?
    rel = path.sub(%r{\Aapp/[^/]+/(?:concerns/)?},"").sub(/\.rb$/,".rbs")
    next unless File.file?(File.join(root,rel))
    original = File.read(File.join(root,rel))
    next unless original.lines[1].match?(/^(?:class|module) ::#{Regexp.escape(owner)}(?: |$)/)
    sig = original
    mod.body.body.grep(Prism::ConstantWriteNode).each do |n|
      kind = NumericConstants.literal(n.value) or next
      next unless writes.fetch(n.name).one? && owners.fetch(owner).first.fetch("constants").include?(n.name.to_s)
      before = "  #{n.name}: untyped\n"
      next unless sig.lines.count(before)==1 && sig.lines.take_while { _1.chomp!="end" }.include?(before)
      sig = sig.sub(before,"  #{n.name}: #{kind}\n")
      proof << {path:,owner:,name:n.name,offset:n.location.start_offset,literal:n.value.slice,kind:,rel:}
    end
    next if sig==original
    RBS::Parser.parse_signature(sig)
    target = File.join(out,rel)
    raise if File.exist?(target)
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target,sig)
  end
  puts proof.map { |r| "#{r[:owner]}::#{r[:name]} #{r[:kind]}" }
  File.write(out+".json",JSON.generate(data.merge(numeric_constants:{proof:,
    assumes:"normal class load and constant lookup, no reflective replacement or writes outside indexed sources. Revoke on source, boot or load change."})))
end
