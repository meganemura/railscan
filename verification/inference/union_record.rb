# frozen_string_literal: true
require_relative "fresh_record"

# One constructor parameter stored in a record component. Preserve the
# class-wide field type while refining the method on fresh receivers.
module UnionRecord
  module_function

  def derive(source,raw,proof,closed:)
    return unless closed && proof[:entry][:exact] && proof[:entry][:stable] && proof[:entry][:standard]
    partial = proof[:partial]
    row = partial[:row]
    return unless row[:source] == Digest::SHA256.hexdigest(source) && partial[:rbs] == Digest::SHA256.hexdigest(raw)
    return unless partial[:missing].one? && row[:params].empty? && proof[:evidence].any?
    unknown,field,site = partial[:missing].first
    return unless proof[:evidence].all? { _1[:cell] == [unknown,field,site] }
    types = proof[:evidence].map { _1[:type] }.uniq.sort
    return unless types.size >= 2 && !types.include?("nil")
    bound = types.join(" | ")
    nullable = "(#{bound} | nil)"
    owner = row[:owner]
    return unless raw.lines.grep(/^class ::#{owner}$/).one? && !raw.include?("def self.new:")
    return unless raw.include?("  #{field}: #{bound} | nil\n")
    return unless raw.lines.grep(/^  def initialize: \(#{Regexp.escape(bound)} \w+\).* -> void$/).one?
    parts = row[:fields].keys.map do |key|
      value = key == unknown ? "Item" : partial[:rules].fetch(key)[:type]
      "#{key}: #{value}"
    end
    header = "class ::#{owner}[Item < #{nullable} = #{nullable}]"
    new_method = "  def self.new: [T < (#{bound})] (T) -> ::#{owner}[T]"
    text = partial[:text].sub(/^class ::#{owner}$/) { header+"\n"+new_method }
    return unless text.sub!(/(def #{row[:name]}: .* -> )untyped$/) { $1+"{ #{parts.join(', ')} }" }
    if ENV["UNION_FIELD"]
      text.sub!("  #{field}: #{bound} | nil\n","  #{field}: Item\n") or raise
      text.sub!("def initialize: (#{bound} ", "def initialize: (Item ") or raise
    end
    RBS::Parser.parse_signature(text)
    {status: :conditional,proof:,text:,field:,types:,requires:"complete ordinary constructor family, no post-construction writes or reinitialization, no foreign specialization"}
  end
end
