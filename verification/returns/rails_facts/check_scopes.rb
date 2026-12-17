# frozen_string_literal: true

require "json"
raise unless Rails.env.test?
Rails.application.eager_load!
def samples(type,param)
  if type.end_with?("?")
    return [nil] + samples(type.delete_suffix("?"),param)
  end
  if type.start_with?("(")
    return type[1...-1].split(" | ").flat_map { samples(_1,param) }
  end
  case type
  when "::Integer" then [1]
  when "::String" then ["example"]
  when /\A::Array\[(.+)\]\z/
    [[],[samples(Regexp.last_match(1),param).first]]
  when /\A::(\w+)::ActiveRecord_Relation\z/
    [Regexp.last_match(1).constantize.none]
  when /\A::\w+\z/
    klass = type.constantize
    raise unless klass < ActiveRecord::Base
    [klass.new]
  when /\A\{ /
    site,fields = param.fetch("samples").first
    source = Rails.root.join(site.fetch("path"))
    raise unless Digest::SHA256.file(source).hexdigest == site.fetch("sha")
    nodes = [Prism.parse_file(source.to_s).value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    constant = nodes.grep(Prism::ConstantWriteNode).find { _1.location.start_offset == site.fetch("offset") }
    [constant.value.elements.filter_map do |pair|
      next unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key && fields.key?(pair.key.unescaped)
      v = pair.value
      [pair.key.unescaped.to_sym,Prism::StringNode === v ? v.unescaped : v.value]
    end.to_h]
  else raise ArgumentError, type
  end
end

require "prism"
observed = []
ActiveRecord::Base.while_preventing_writes do
  JSON.parse(File.read(ARGV.fetch(0))).fetch("rows").each do |row|
    next unless row["kind"] == "scope" && row["type"]
    owner = row.fetch("owner").constantize
    method = row.fetch("name").delete_prefix("self.")
    state,params = row.fetch("deps")
    sets = params.map { samples(_1.fetch("type"),_1) }
    required = params.count { !_1["optional"] }
    (required..params.size).each do |size|
      cases = size.zero? ? [[]] : sets.first.product(*sets.take(size).drop(1))
      cases.each do |args|
        item = {owner:owner.name,method:,inputs:args.map { _1.class.name },keys:state.last}
        begin
          relation = owner.public_send(method,*args)
          item[:result] = relation.class.name
          item[:valid] = relation.is_a?(ActiveRecord::Relation) && relation.klass == owner &&
            relation.group_values.map(&:to_s) == state.last
        rescue StandardError => e
          item[:held] = e.class.name
        end
        observed << item
      end
    end
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate(observed)) }
p observed.map { _1.fetch(:valid,:held) }.tally
raise if observed.empty? || observed.any? { _1[:valid] == false }
