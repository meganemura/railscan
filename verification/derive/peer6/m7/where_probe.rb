require_relative "scope_body"
require "active_record"
raise unless ActiveRecord::VERSION::STRING == "8.1.4.1"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items)
class Item < ActiveRecord::Base
end
samples = %w[where where(*[]) where(**{}) where(*[*[]]) where({}) where(*[{}]) where(*[],id:1) where(nil,*[]) where(*[],**{}) where(**{},id:1) where(*[*[],{}]) where(*[{}],**{})]
rows = samples.map do |source|
  parsed = Prism.parse(source)
  raise unless parsed.success?
  call = parsed.value.statements.body.first
  shape = WhereExpansion.fragments(call.arguments&.arguments || [])
  result = Item.class_eval(source)
  raise source unless result.is_a?(ActiveRecord::Relation) || result.is_a?(ActiveRecord::QueryMethods::WhereChain)
  [source,shape,lower(call),result.is_a?(ActiveRecord::Relation)]
end
path = ARGV.fetch(0)
File.write("#{path}/where.json",JSON.pretty_generate(rows))
file = "#{path}/fragments.json"
File.write(file,JSON.generate(rows.map { |r| r[1] }))
log,status = Open3.capture2e("lean","--run","#{__dir__}/WhereExpansion.lean",file)
raise log unless status.success?
puts log
flags = JSON.parse(log.lines.last)
raise unless flags == rows.map(&:last) && flags == rows.map { |r| r[2] == {whereArgs:{r:"base"}} }
p flags.tally
chains = %w[where(*[]).not(id:1) where(**{}).not(id:1) where(*[*[]],**{}).not(id:1) where(*[]).not(id:1).where(*[],id:2)]
unknown = %w[where(*xs).not(id:1) where(**opts).not(id:1) where(*[{}]).not(id:1)]
exprs = (chains+unknown).map do |s|
  tree = Prism.parse(s)
  raise s unless tree.success?
  lower(tree.value.statements.body.first)
end
chains.each { |s| raise s unless Item.class_eval(s).is_a?(ActiveRecord::Relation) }
file = "#{path}/chains.json"
File.write(file,JSON.generate(exprs))
log,status = Open3.capture2e("lean","--run","#{__dir__}/ScopeBody.lean",file)
raise log unless status.success?
flags = JSON.parse(log.lines.last)
raise flags.inspect unless flags == [true]*chains.size + [false]*unknown.size
p flags
