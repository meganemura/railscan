# frozen_string_literal: true
require "digest"
require "json"
require "prism"
require "rbs"
require File.expand_path(ARGV.shift)
dir,data,columns,out = ARGV
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
root = Rails.root.to_s
original = %w[scarp steep].map { JSON.parse(File.read("#{dir}/#{_1}.json")).last }
raise unless original.all? { _1.fetch("entries").empty? }
missing = original.map { _1["calls"].reject { |c| c[1] == "typed" }.map(&:first).tally }
raise unless missing.uniq.one? && missing.first.values.all? { _1 == 1 }
rows = Inventory.measure(root,"#{dir}/wide/sig")
index = Inventory.index("#{dir}/wide/sig")
links = {}
record = lambda do |row,call,receiver,owner,result,dependencies|
  loc = call.location
  id = [row[:path],{"line"=>loc.start_line,"column"=>loc.start_character_column},
       {"line"=>loc.end_line,"column"=>loc.end_character_column},call.name.to_s]
  next unless missing.first.key?(id)
  raise if links.key?(id)
  raise unless original.all? { _1["sources"].fetch(row[:path]) == row[:sha] }
  method = Object.const_get(receiver).instance_method(call.name)
  raise unless "::#{method.owner.name}" == owner && method.parameters.none? { [:req,:keyreq].include?(_1.first) }
  links[id] = {id:,source:row.slice(:path,:sha,:key,:site,:body),receiver:,owner:,result:,dependencies:,
               definition:method.source_location,normal_only:true,verified:false}
end
products = JSON.parse(File.read("#{data}/sparse.json")).fetch("proof")
products.each do |p|
  next unless p["method"]
  row = rows.find { _1[:key].map(&:to_s) == p["key"] && _1[:sha] == p["sha"] && _1[:body] == p["body"] }
  raise unless row
  call = row[:node].body.body.first
  receiver,name = p["method"]
  raise unless call.name.to_s == name && p["result"] == row[:decl]
  record.call(row,call,receiver,p["lookup"].last,row[:types].last,p)
end
checkpoint = links.size
items = JSON.parse(File.read(columns)).fetch("items")
unless ENV["NO_COLUMNS"]
  rows.each do |row|
    body = row[:node].body
    next unless Prism::StatementsNode === body && body.body.one?
    call = body.body.first
    next unless Prism::CallNode === call && call.safe_navigation? && !call.arguments && !call.block
    field = call.receiver
    next unless Prism::CallNode === field && field.name == :first && field.safe_navigation? && !field.arguments && !field.block
    first = field.receiver
    next unless Prism::CallNode === first && first.name == :first && !first.arguments && !first.block
    producer = first.receiver
    next unless Prism::CallNode === producer && !producer.receiver && !producer.arguments && !producer.block
    found = items.select { _1["key"] == [row[:key].first,"instance",producer.name.to_s] && _1["selector"] == "pluck" }
    next unless found.one?
    item = found.first
    next unless item["cols"].size >= 2 && item["types"].none?(&:nil?) && item["cols"].none?(&:nil?)
    raise unless Digest::SHA256.file(item["path"]).hexdigest == item["sha"]
    model = Object.const_get(item["model"])
    raise unless model.all.method(:pluck).owner == ActiveRecord::Calculations
    item["types"].zip(item["cols"]).each do |fact,col|
      raise unless model.columns_hash.fetch(col).null == fact["schema"]["null"]
      next unless (adapter = fact["adapter"])
      raise unless Digest::SHA256.file(adapter["path"]).hexdigest == adapter["sha"]
      type = model.type_for_attribute(col)
      raise unless type.class.name == adapter["adapter"]
      raise if adapter["reader"] && type.public_send(adapter["reader"]).name != adapter["reads"]
    end
    types = item["types"].map { _1["type"] }
    next unless types.first.match?(/\A::[A-Z][\w:]*\z/)
    record.call(row,first,"::Array","::Array","[#{types.join(', ')}]?",item)
    record.call(row,field,"::Array","::Array","#{types.first}?",item)
    members = index[[types.first,:instance,call.name]]
    next unless members.one?
    m = members.first.last
    next unless m.overloads.one?
    fn = m.overloads.first.method_type.type
    next unless fn.required_positionals.empty? && fn.required_keywords.empty? && fn.return_type.to_s.match?(/\A::[A-Z][\w:]*\z/)
    record.call(row,call,types.first,types.first,"#{fn.return_type}?",{item:,decl:m.location.source})
  end
end
p [checkpoint,links.size,missing.first.size]
File.write(out,JSON.pretty_generate({verified:false,links:links.values,pending:missing.first.keys-links.keys,
  assumes:"conditional dispatch only on non-nil paths; direct unmodified tuple projection, immutable native Data update, unique stable method lookup; never use for rename"}))
