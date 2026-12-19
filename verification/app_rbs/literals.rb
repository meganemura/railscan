# frozen_string_literal: true
require "json"
require "prism"
require "digest"

def symbol(x)
  x.unescaped if Prism::SymbolNode === x
end

def lower(source)
  parsed = Prism.parse(source)
  return unless parsed.success? && parsed.value.statements.body.one?
  n = parsed.value.statements.body.first
  return unless Prism::CallNode === n && n.receiver.nil? && n.name == :create && !n.block
  args = n.arguments&.arguments&.dup || []
  return unless symbol(args.shift) == "domain"
  out = []
  if symbol(args.first)
    return unless symbol(args.shift) == "github_with_selector"
    out << '.trait "github_with_selector"'
  end
  unless args.empty?
    return unless args.one? && Prism::KeywordHashNode === args.first
    seen = []
    args.first.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::StringNode === pair.value
      key = symbol(pair.key)
      return unless %w[domain selector replacement].include?(key) && !seen.include?(key)
      seen << key
      out << ".field #{key.dump}"
    end
  end
  out
end

inventory,root = ARGV
sites = JSON.parse(File.read(inventory)).fetch("calls").select { _1["factory"] == "domain" }
raise unless sites.map { _1.fetch("position").first }.sort == [66,67,79,90,99]
puts "import Returns\nopen AppRBS"
sites.each do |site|
  raise unless site.fetch("path") == "spec/models/domain_spec.rb"
  source = File.binread(File.join(root,site.fetch("path")))
  raise unless Digest::SHA256.hexdigest(source) == site.fetch("sha")
  _,lo,hi = site.fetch("origin")
  expr = source.byteslice(lo...hi)
  args = lower(expr) or raise expr
  raise if lower(expr + " { |d| d.id = nil }")
  puts "-- #{lo}...#{hi}"
  puts "example : fixture [#{args.join(',')}] = some \"::Domain\" := by decide +kernel"
end
['selector: s','selector: "x#{s}"','**opts',':unknown','selector: "a", selector: "b"',
 'selector: String.new("abc")','&block','*traits'].each do |tail|
  raise tail if lower("create(:domain, #{tail})")
end
puts "example : fixture [.external] = none := by decide +kernel"
