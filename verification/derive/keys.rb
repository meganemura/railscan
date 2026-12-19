# frozen_string_literal: true
require_relative "inventory"
require "open3"
require "active_support/inflector"

module Keys
  extend self
  def projection(r)
    m = r[:node]
    return unless Prism::SelfNode === m.receiver && r[:params].one? &&
      m.parameters.requireds.one? && Prism::RequiredParameterNode === m.parameters.requireds.first
    return unless Prism::StatementsNode === m.body && m.body.body.one?
    send = m.body.body.first
    return unless Prism::CallNode === send && !send.receiver && !send.block &&
      [:find_by,:find_by!].include?(send.name) && send.arguments&.arguments&.one?
    kw = send.arguments.arguments.first
    return unless Prism::KeywordHashNode === kw && kw.elements.one?
    pair = kw.elements.first
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
    value = pair.value
    value = value.value if Prism::ImplicitNode === value
    return unless Prism::LocalVariableReadNode === value && value.name.to_s == r[:params].first
    {column:pair.key.unescaped,op:send.name.to_s,formal:r[:params].first,forwarded:value.name.to_s}
  end

  def parse(text)
    entries = {}
    RBS::Parser.parse_signature(text).last.each do |d|
      raise unless d.members.one?
      m = d.members.first
      k = [d.name.to_s,m.kind.to_s,m.name.to_s]
      raise if entries.key?(k) || !m.overloads.one? || m.overloading?
      mt = m.overloads.first.method_type
      raise unless !mt.block && mt.type_params.empty? && ["","::String"].include?(mt.type.param_to_s)
      entries[k] = mt.type.required_positionals.map { _1.type.to_s } + [mt.type.return_type.to_s]
    end
    entries
  end
end

if $PROGRAM_NAME == __FILE__
  root,input,out = ARGV
  Dir.mkdir(out)
  prior = JSON.parse(File.read("#{input}/cases.json")).first
  rows = Inventory.sources(root)
  counts = rows.map { _1[:key] }.tally
  ids = rows.flat_map do |r|
    (0..r[:params].size).map { JSON.generate([*r.values_at(:key,:path,:sha,:site),_1]) }
  end
  raise unless ids == prior["actual"].map(&:first)
  schema = File.read("#{root}/db/schema.rb")
  sha = Digest::SHA256.hexdigest(schema)
  raise unless sha == prior.fetch("schema_sha")
  keys = rows.filter_map do |r|
    info = Keys.projection(r)
    next unless info && counts[r[:key]] == 1
    model = r[:key].first
    name = model.delete_prefix("::")
    next unless name.match?(/\A[A-Z][a-z]+\z/)
    file = File.read("#{root}/#{r[:path]}")
    classes = Prism.parse(file).value.statements.body.grep(Prism::ClassNode)
    next unless classes.one? && classes.first.constant_path.slice == name &&
      classes.first.superclass&.slice == "ApplicationRecord" &&
      classes.first.body.body.any? { |m| Prism::DefNode === m && m.location.start_offset == r[:site][1] } &&
      !file.match?(/self\.table_name|private_class_method/)
    table = ActiveSupport::Inflector.tableize(name)
    tables = schema.scan(/^  create_table "#{table}".*?^  end$/m)
    next unless tables.one?
    lines = tables.first.lines.grep(/^    t\.string "#{Regexp.escape(info[:column])}"(?:,|$)/)
    next unless lines.one?
    arg,ret = ids.select { JSON.parse(_1).first == JSON.parse(r[:key].to_json) }
    info.merge(schemaColumn:lines.first.split('"')[1],schemaTable:tables.first.split('"')[1],model:model,method:r[:key].last,sql:"string",table:table,source:lines.first.strip,
      arg:arg,ret:ret)
  end
  raise if keys.empty?
  base = File.read("#{input}/arm0.rbs")
  deps = %w[dispatch schema stringEquality find_by find_by!]
  arms = [nil,*deps].map.with_index do |withdraw,i|
    text = base + keys.filter_map do |k|
      next unless !withdraw || (withdraw.start_with?("find_by") && withdraw != k[:op])
      result = k[:model] + (k[:op] == "find_by" ? "?" : "")
      "class #{k[:model]}\n  def self.#{k[:method]}: (::String) -> #{result}\nend\n"
    end.join
    File.write("#{out}/arm#{i}.rbs",text)
    index = Keys.parse(text)
    actual = ids.map do |id|
      key,_,_,_,slot = JSON.parse(id)
      [id,index[key]&.fetch(slot)]
    end
    raise unless actual.count(&:last) == index.values.sum(&:size)
    p [withdraw,actual.count(&:last),index.size]
    {available:deps-[withdraw],actual:actual}
  end
  valid = arms.size
  first = arms.first
  keys.each do |k|
    bad = first[:actual].map(&:dup)
    bad.assoc(k[:ret])[1] = k[:op] == "find_by" ? k[:model] : k[:model]+"?"
    arms << first.merge(actual:bad)
  end
  arms << first.merge(actual:first[:actual].drop(1))
  arms << first.merge(available:[])
  path = "#{out}/keys.json"
  File.write(path,JSON.generate({prior:prior,keys:keys,arms:arms,schema_sha:sha}))
  log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"keys")
  File.write("#{out}/audit.log",log)
  raise log unless ok && JSON.parse(log.lines.last) == [true]*valid+[false]*(arms.size-valid)
  puts log.lines.last
end
