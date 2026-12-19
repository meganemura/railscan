# frozen_string_literal: true

require "fileutils"
require File.expand_path("verification/derive/inventory")

# Synthesize only the literal overload needed by the isolated app. Keep
# the original, including its untyped result, as the final overload.
root,source,out = ARGV
raise if File.exist?(out)
models = JSON.parse(File.read("#{root}/.sigfactory/facts.json")).fetch("models")
owner = "::ActiveModel::Attributes::Normalization::ClassMethods"
locations = Inventory.index(source)[[owner,:instance,:normalizes]]
raise unless locations.one?
file,member = locations.first
groups = Hash.new { |h,k| h[k] = [] }
Dir.glob("app/**/*.rb",base:root).sort.each do |path|
  src = File.read(File.join(root,path))
  tree = Prism.parse(src)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if n.is_a?(Prism::CallNode) && n.name == :normalizes
      args = n.arguments&.arguments || []
      first,kw = args
      if first.is_a?(Prism::SymbolNode) && first.unescaped.match?(/\A\w+\z/)
        keys = kw.is_a?(Prism::KeywordHashNode) ? kw.elements : []
        pair = keys.first
        ok = !n.receiver && !n.block && args.size == 2 && keys.one? && pair.is_a?(Prism::AssocNode) &&
             pair.key.slice == "with:" && pair.value.is_a?(Prism::LambdaNode)
        groups[first.unescaped] << {path:,sha:Digest::SHA256.hexdigest(src),site:n.location.start_line,ok:}
      end
    end
    false
  end
end
proof = []
groups.each do |field,sites|
  next unless sites.all? { _1[:ok] }
  attrs = models.filter_map do |m|
    attr = m["attributes"].find { _1["name"] == field }
    [m["name"],attr] if attr
  end
  types = attrs.map { _1.last["reads"] }.uniq
  next unless types.one? && types.first&.match?(/\A::[A-Z]\w*(::\w+)*\z/)
  next unless sites.all? { |s| models.any? { |m| m["path"] == s[:path] && attrs.map(&:first).include?(m["name"]) } }
  proof << {field:,sites:,attrs:,overload:"(:#{field}, with: ^(#{types.first}) -> untyped, ?apply_to_nil: false) -> untyped"}
end
FileUtils.mkdir_p(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
unless proof.empty?
  text = File.read("#{dest}/#{file}")
  position = member.overloads.first.method_type.location.start_pos
  text.insert(position,proof.map { _1[:overload] + "\n                 | " }.join)
  RBS::Parser.parse_signature(text)
  File.write("#{dest}/#{file}",text)
end
File.write("#{out}/normalizations.json",JSON.pretty_generate({proof:,verified:false,
  axioms:["normalizes receives the post-cast value, skipping nil unless apply_to_nil is true"],
  requires:["effective Rails macro, ordinary column casts, all applicable owners and literal calls accounted for",
            "no unrelated registration, attribute override, or external dispatch selecting this overload"],
  revoke:"discard for any change of registration, schema or call set"}))
p proof.map { _1[:overload] }
