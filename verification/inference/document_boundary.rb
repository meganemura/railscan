# frozen_string_literal: true
require "json"
require "digest"

module DocumentBoundary
  module_function
  def domain(source:,parse_times:,plain_decoder:,fresh:)
    return :hold unless plain_decoder
    return :wrapped_document if source==:environment_success
    return :hold unless source==:persisted && fresh
    return :document if parse_times==false || parse_times.nil?
    :hold
  end

  def branches(options)
    # JSON null is wrapped in [nil], which is truthy. A parser exception
    # is different: only absence and rescued parse failure reach fallback.
    env = domain(source: :environment_success,**options)
    db = domain(source: :persisted,**options)
    {parsed:env,missing:db,parser_error:db}
  end

  def proof(ledger,options)
    d = JSON.parse(File.read(ledger))
    arms = branches(options)
    affected = d["evidence"].filter_map do |row|
      flow = row.dig("origin","document_flow")
      next unless flow
      {key:row["key"],field:flow.fetch("fields"),model:flow.fetch("model_path"),
        sites:flow.fetch("site"),allow_document_input:!arms.value?(:hold)}
    end
    raise if affected.empty?
    {boot:d["boot"],ledger:Digest::SHA256.file(ledger).hexdigest,options:,arms:,affected:,
     assumes:"Standard string keys and JSON.parse, ordinary Rails JSON coder without object hooks. A nil parse_times value is an observed nil; unknown must be :unknown. Recompute on boot, coder, options or source changes. Conditional research only."}
  end
end

if $PROGRAM_NAME==__FILE__
  ledger,out = ARGV
  rows = [:unknown,nil,false,true].map do |setting|
    DocumentBoundary.proof(ledger,{parse_times:setting,plain_decoder:true,fresh:true})
  end
  File.write(out,JSON.pretty_generate(rows))
  p rows.map { [_1[:options][:parse_times],_1[:arms],_1[:affected].count { |v| v[:allow_document_input] }] }
end
