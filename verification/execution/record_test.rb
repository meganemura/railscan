require "active_record"
require "sqlite3"
require "open3"
require "json"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
class Entry < ActiveRecord::Base
  def to_param = label
end

def state(row)
  v = row.to_param
  [v.nil? ? "null" : {str: {s: v}}, row.persisted?]
end

def write(row)
  row.save!
  true
rescue ActiveRecord::NotNullViolation
  false
end

def observe(nn, initial)
  Entry.connection.create_table(:entries, force: true) { |t| t.string :label, null: !nn, default: initial }
  Entry.reset_column_information
  row = Entry.new
  states = [state(row)]
  row.label = nil
  states << state(row)
  ins = write(row)
  states << state(row)
  row = Entry.create!(label: "seed")
  states << state(row)
  row = Entry.find(row.id)
  states << state(row)
  row.label = nil
  states << state(row)
  upd = write(row)
  states << state(row)
  states << state(row.reload)
  {states: states,writes: [ins,upd]}
end

site = "fixture:label"
body = {node: {op: "seq",arg: "",xs: [{node: {op: "call",arg: site,xs: [{node: {op: "self",arg: "",xs: []}}]}}]}}
cases = [true,false].product([nil,"","default"])
input = cases.map { |nn,initial| {nn: nn,initial: initial,site: site,body: body}.to_json }.join("\n")
out,ok = Open3.capture2("lean","--run","RecordProbe.lean",stdin_data: input+"\n")
abort out unless ok.success?
expected = out.lines.map { |l| JSON.parse(l) }
abort "count" unless expected.size == cases.size
cases.each_with_index do |(nn,initial),i|
  actual = JSON.parse(observe(nn, initial).to_json)
  abort "#{i} #{actual.inspect} != #{expected[i].inspect}" unless actual == expected[i]
end
puts "ActiveRecord #{ActiveRecord.version}: #{cases.size*8} reader/persisted pairs and #{cases.size*2} write results matched"
