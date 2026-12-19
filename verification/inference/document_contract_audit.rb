# frozen_string_literal: true
require_relative "json_array_exit"
require_relative "document_array"

module DocumentContractAudit
  module_function
  def parser?(decl,row,root,data)
    return false unless row && row.dig("origin","json") && row["boot"]==data["boot"]
    return false unless decl.kind==:singleton && decl.overloads.one?
    result = decl.overloads.first.method_type.type.return_type.to_s
    return false unless result=="::Array[::document_value] | nil"
    return false unless decl.location.source.end_with?(row["after"].rstrip)
    path = row.dig("origin","path")
    src = File.read(File.join(root,path))
    return false unless Digest::SHA256.hexdigest(src)==data["sources"][path]
    tree = Prism.parse(src)
    return false unless tree.success?
    defs = tree.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice==row["key"].first }
      .flat_map { _1.body.body.grep(Prism::SingletonClassNode) }.select { Prism::SelfNode === _1.expression }
      .flat_map { _1.body.body.grep(Prism::DefNode) }.select { _1.name==decl.name && !_1.receiver }
    defs.one? && JsonArrayExit.match(defs.first)
  end

  def audit(root,dir,ledger)
    data = JSON.parse(File.read(ledger))
    aliases = File.read(File.join(dir,"document_value.rbs"))
    raise unless aliases.strip=="type document_value = "+DocumentArray::DOMAIN.join(" | ")
    rows = []
    Dir.glob(File.join(dir,"**/*.rbs")).sort.each do |p|
      src = File.read(p)
      next unless src.include?("document_value")
      next if p==File.join(dir,"document_value.rbs")
      accounted = 0
      RBS::Parser.parse_signature(src).last.each do |owner|
        next unless owner.respond_to?(:members)
        owner.members.grep(RBS::AST::Members::MethodDefinition).each do |decl|
          hits = decl.location.source.scan("document_value").size
          next if hits.zero?
          accounted += hits
          key = [owner.name.to_s.delete_prefix("::"),decl.kind.to_s,decl.name.to_s]
          entries = data["evidence"].select { _1["key"]==key }
          ok = entries.one? && parser?(decl,entries.first,root,data)
          rows << [key,ok ? "conditional JSON.parse" : "hold"]
        end
      end
      rows << [p,"hold"] unless src.scan("document_value").size==accounted
    end
    rows
  end
end
if $PROGRAM_NAME==__FILE__
  rows = DocumentContractAudit.audit(*ARGV)
  p rows
  exit 1 if rows.any? { _1.last=="hold" }
end
