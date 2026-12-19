# frozen_string_literal: true
require_relative "document_record"
require_relative "document_boundary"

module NormalizationImage
  module_function
  # The conversions consume any finite array of standard values. No
  # assumption about element count or the preimage of to_s is needed.
  def evidence(fn,ledger_row,normal_string:,ordinary_array:)
    return unless normal_string && ordinary_array
    callee,fields = DocumentRecord.infer(fn)
    prior = ledger_row.dig("origin","record")
    return unless callee && prior && prior["callee"]==callee && prior["fields"]==fields
    return unless fn.body.body[4].statements.body.all? { |node|
      node.slice=="return" || node.slice.start_with?("Rails.logger.warn(")
    }
    {key:ledger_row["key"],fields:,nullable:true,callee:,normal_only:true,
     rules:["Hash guard or nil","Array conversion normal result is an array of unknown length",
       "element to_s, strip and downcase yield strings","select retains strings",
       "empty list or missing canonical value exits nil","presence fallback uses nonempty first",
       "optional list maps to strings or nil"],
     depends:["ordinary JSON or date/time leaves; standard Array, to_s, and presence",
       "ordinary Hash and nil checks, canonical string-or-nil contract, no mutation or nonlocal returns"],
     revokes_on:["changed bodies, conversion hooks, writers, effects or return contract"],
     does_not_require:["parse_json_times value","singleton coercion","global input declaration"]}
  end
end

if $PROGRAM_NAME==__FILE__
  app,ledger,out = ARGV
  d = JSON.parse(File.read(ledger))
  rows = d["evidence"].select { _1.dig("origin","document_flow") && _1.dig("origin","record") }
  raise unless rows.one?
  row = rows.first
  path = row.dig("origin","document_flow","path")
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src)==d["sources"][path]
  tree = Prism.parse(src)
  raise unless tree.success?
  cls = tree.value.statements.body.first
  defs = cls.body.body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression }
    .flat_map { _1.body.body.grep(Prism::DefNode) }.select { _1.name.to_s==row["key"].last }
  raise unless defs.one?
  image = NormalizationImage.evidence(defs.first,row,normal_string:true,ordinary_array:true) or raise
  File.write(out,JSON.pretty_generate({boot:d["boot"],ledger:Digest::SHA256.file(ledger).hexdigest,image:}))
  p image[:fields]
end
