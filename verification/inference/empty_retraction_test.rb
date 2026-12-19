# frozen_string_literal: true
require_relative "spine_cache"
require_relative "empty_enumeration"
require "json"
log = File.readlines(ARGV.fetch(0)).grep(/^\{/).map { JSON.parse(_1,symbolize_names:true) }
entry = log.find { _1[:narrowed] }.fetch(:narrowed).fetch(:entry)
cache = log.find { _1[:cache] }.fetch(:cache)
cache[:reader] = cache[:reader].to_sym
cache[:field] = cache[:field].to_sym
cache[:proof][:spine][:method] = cache[:proof][:spine][:method].to_sym
source = File.read(File.join(__dir__,"spine_live.rb"))
body = source.split("source = <<~APP\n",2).last.split("\nAPP\n",2).first.gsub(/^  /,"")
body = body.sub(/end\s*\z/, "  def wrapped = rows.map(&:gift_wrap?)\nend\n")
raw = "  def rows: () -> (#{cache[:values].join(' | ')})\n"
raise unless EmptyEnumeration.refine(cache,body,raw,entry)
["rows.first","rows","@rows","rows << nil","rows.each(&:gift_wrap?)"].each do |other|
  changed = body.sub(/end\s*\z/,"  def leak = #{other}\nend\n")
  # Negative structural test: bypass the stale-source rejection alone
  # to ensure the extra read independently defeats the projection.
  local = Marshal.load(Marshal.dump(cache))
  local[:proof][:spine][:source] = Digest::SHA256.hexdigest(changed)
  raise if EmptyEnumeration.refine(local,changed,raw,entry)
end
