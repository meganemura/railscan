# frozen_string_literal: true
require "rbs"
require "json"
require "digest"
require "prism"

# Read-only image of Kernel.Array. Do not infer write permissions from this view.
module DocumentArray
  module_function
  D = "::document_value"
  SCALARS = %w[::String ::Integer ::Float bool].freeze
  A = "::Array[#{D}]"
  H = "::Hash[::String, #{D}]"
  DOMAIN = [*SCALARS,"nil",A,H].freeze

  def image(text)
    type = RBS::Parser.parse_type(text,require_eof:true)
    parts = RBS::Types::Union === type ? type.types : [type]
    arms = parts.map(&:to_s).flat_map { _1==D ? DOMAIN : [_1] }.uniq
    return if arms.empty? || !(arms-DOMAIN).empty?
    arms.to_h do |a|
      shape = case a
      when "nil" then [0,0,"[]","empty"]
      when A then [0,nil,A,"identity"]
      when H then [0,nil,"::Array[[::String, #{D}]]","pairs"]
      else [1,1,"[#{a}]","singleton"]
      end
      [a,shape]
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  domain = File.read(File.join(dir,"document_value.rbs"))
  raise unless domain.strip=="type document_value = "+DocumentArray::DOMAIN.join(" | ")
  files = JSON.parse(File.read(aligned)).to_h { |f| [f.fetch("path"),f] }
  results = data.fetch("evidence").flat_map do |e|
    flow = e.dig("origin","document_flow")
    next [] unless flow && e["after"].include?("(::document_value ")
    path = flow.fetch("path")
    src = File.read(File.join(app,path))
    row = files.fetch(path)
    raise unless Digest::SHA256.hexdigest(src)==row["sha"] && row["sha"]==data["sources"][path]
    tree = Prism.parse(src)
    raise unless tree.success?
    body = tree.value.statements.body.first.body
    defs = body.body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression }
      .flat_map { _1.body.body.grep(Prism::DefNode) }.select { _1.name.to_s==e["key"].last }
    raise unless defs.one?
    region = defs.first.location
    row.fetch("pairs").filter_map do |site,a,b|
      s,t,name = site
      next unless name=="Array" && region.start_offset<=s && t<=region.end_offset
      next unless [a,b].all? { _1["kind"]=="typed" && _1["method_decls"]==["::Kernel#Array"] }
      next unless a["arguments"]&.one? && a["return_type"]==b["return_type"]
      arg = a["arguments"].first.fetch("type")
      arms = DocumentArray.image(arg) or next
      {path:,site:,key:e["key"],observed:a["return_type"],input:arg,arms:,read_elements:DocumentArray::D,
       assumptions:"standard JSON domain, recorded input type from first checker, paired Kernel dispatch, no overrides, read only; invalidate on source, method evidence, adapter, type or dispatch change"}
    end
  end
  raise if results.empty?
  proof = {boot:data["boot"],ledger:Digest::SHA256.file(ledger).hexdigest,aligned:Digest::SHA256.file(aligned).hexdigest,
    domain:Digest::SHA256.hexdigest(domain),sites:results}
  File.write(out,JSON.pretty_generate(proof))
  p results.map { [_1[:site],_1[:arms].size] }
end
