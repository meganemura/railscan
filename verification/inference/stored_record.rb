# frozen_string_literal: true
require_relative "record_cells"

module StoredRecord
  module_function

  # Retain unknown keys in the row. A known projection does not justify
  # emitting a signature for the entire producer.
  def project(source,row,raw,boot,snapshot)
    return unless boot && row[:source] == Digest::SHA256.hexdigest(source) && row[:params].empty?
    return unless snapshot[:failed].empty? && RBS::Parser.parse_signature(raw).last.map { _1.name.to_s } == ["::#{row[:owner]}"]
    cls = Prism.parse(source).value.statements.body.first
    rules = {}
    missing = []
    row[:fields].each do |key,(kind,name,site)|
      return unless kind == :field
      lines = raw.lines.grep(/^  #{Regexp.escape(name.to_s)}: /)
      type = lines.one? && lines.first[/^  @\w+: (::Integer|::String|::Symbol) \| nil$/,1]
      if type
        rules[key] = {site:,type:type+"?",declaration:lines.first.chomp}
      else
        missing << [key,name,site]
      end
    end
    exits = []
    projected = raw.dup
    cls.body.body.grep(Prism::DefNode).each do |fn|
      next if fn.receiver || !fn.body.is_a?(Prism::StatementsNode) || !fn.body.body.one?
      read = fn.body.body.first
      next unless Prism::CallNode === read && !read.block && !read.safe_navigation? && read.name == :[] &&
        read.arguments&.arguments&.one? && Prism::SymbolNode === read.arguments.arguments.first
      call = read.receiver
      next unless Prism::CallNode === call && !call.receiver && !call.arguments && !call.block && call.name == row[:name]
      key = read.arguments.arguments.first.unescaped
      rule = rules[key] or next
      hits = snapshot[:calls].select { _1[:line] == call.message_loc.start_line && _1[:name].to_s == call.name.to_s }
      next unless hits.one? && hits.first[:reached] == ["::#{row[:owner]}##{row[:name]}"]
      next unless projected.sub!(/(def #{Regexp.escape(fn.name.to_s)}: .* -> )untyped$/) { $1+rule[:type] }
      exits << {method:fn.name,key:,rule:,at:read.message_loc.start_offset,dispatch:hits.first}
    end
    RBS::Parser.parse_signature(projected)
    {status: :conditional,boot:,row:,rules:,missing:,exits:,text:projected,rbs:Digest::SHA256.hexdigest(raw),
     requires:"fresh built-in hash, immediate lookup, exact producer target, no external field mutation, complete field declarations"}
  end
end
