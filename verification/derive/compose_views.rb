# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
root,dir = ARGV
src = "#{dir}/checked/sig"
# No body edits, no narrowing of the constructor inputs.
rows = Inventory.measure(root,src).select { _1[:status] == :partial }
raise unless rows.size == 9
%w[without protocol].each do |mode|
  dst = "#{dir}/#{mode}"
  raise if File.exist?(dst)
  FileUtils.cp_r(src,dst)
  if mode == "without"
    rows.each do |r|
      raise unless r[:key].last == :initialize && r[:types].last == "void"
      path = "#{dst}/#{r[:file]}"
      text = File.read(path)
      raise unless text.sub!("  #{r[:decl]}\n","")
      RBS::Parser.parse_signature(text)
      File.write(path,text)
    end
  else
    # Independent assumption for all inputs: String#cast uses default
    # boolean mappings, and every normal to_s returns a String.
    path = "#{dst}/cast_body.rbs"
    text = File.read(path)
    parent = File.read("#{dst}/active_model/type/value.rbs")
    fallback = parent.lines.grep(/^  def cast: /)
    raise unless fallback.one? && fallback.first.end_with?(" -> untyped\n")
    contract = fallback.first.delete_prefix("  def cast: ").sub(/ -> untyped\n\z/," -> ::String?\n")
    raise unless text.sub!("| ...\n","| #{contract}")
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
