require_relative "forward_catalog"
require "active_record"
require "active_support/testing/time_helpers"
require "sqlite3"
include ActiveSupport::Testing::TimeHelpers
app,base,out = ARGV
raise unless ActiveRecord::VERSION::STRING == "8.1.4.1" && SQLite3::VERSION == "2.10.2"
raw = JSON.parse(pin("#{base}/actual.json","05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"))
path = "app/helpers/traffic_helper.rb"
source = pin("#{app}/#{path}","562c8627bd71050f3becf12900bf6166b3b2266410dc04f4f9d9f2cc6e0c4d15")
schema = pin("#{app}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
load "#{app}/#{path}"
{351=>"traffic_range",353=>"current_activity"}.each do |i,name|
  key,p,sha,(line,lo,hi),slot = JSON.parse(raw.fetch(i).first)
  raise unless key == ["::TrafficHelper","singleton",name] && p == path && Digest::SHA256.hexdigest(source) == sha &&
    TrafficHelper.method(name).source_location.last == line && slot.zero? &&
    source.byteslice(lo...hi).start_with?("def self.#{name}")
end
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db = ActiveRecord::Base.connection
tables = {votes: :updated_at, comments: :created_at, stories: :created_at}
tables.each do |t,col|
  raise unless schema.split(%Q{create_table "#{t}"},2).last.split("  end").first.include?(%Q{t.datetime "#{col}"})
  db.create_table(t) { |c| c.datetime col }
end
samples = []
now = Time.utc(2026,1,2,12,5,0)
travel_to(now) do
  [0,1,2].repeated_permutation(3) do |counts|
    [[],[[1,1,1]],[[2,3,1],[3,2,2]]].each do |past|
      tables.each_key { |t| db.execute("DELETE FROM #{t}") }
      groups = [counts,*past]
      groups.each_with_index do |group,i|
        tables.each_with_index do |(table,col),j|
          group[j].times do
            stamp = db.quote(now - i.hours)
            db.execute("INSERT INTO #{table} (#{col}) VALUES (#{stamp})")
          end
        end
      end
      lo,hi = TrafficHelper.traffic_range
      total = TrafficHelper.current_activity
      raise unless [lo,hi].compact.all?(Integer) && total.is_a?(Integer)
      row = ->(ns) { tables.keys.zip(ns).to_h }
      samples << {current:row.call(counts),periods:groups.select { |g| g.all?(&:positive?) }.map(&row),low:lo,high:hi,total:}
    end
  end
end
raise unless db.select_value("SELECT typeof(9223372036854775807 + 10)") == "real"
file = "#{out}/samples.json"
sig = "#{out}/traffic.rbs"
File.write(file,JSON.generate(samples))
log,status = Open3.capture2e("lean","--run","#{__dir__}/TrafficRange.lean",file,sig)
puts log
raise unless status.success?
decl = RBS::Parser.parse_signature(File.read(sig)).last.fetch(0)
raise unless decl.name.to_s == "::TrafficHelper" && decl.members.size == 2
p decl.members.map { |m| [m.kind,m.name,branches(m)] }
p [SQLite3::SQLITE_VERSION,samples.size,samples.count { |r| r[:low].nil? }]
raise unless decl.members.map { |m| [m.kind,m.name,branches(m)] } ==
  [[:singleton,:traffic_range,["() -> ([ nil, nil ] | [ ::Integer, ::Integer ])"]],
   [:singleton,:current_activity,["() -> ::Integer"]]]
def read_methods(src)
  RBS::Parser.parse_signature(src).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).map { |m| [d.name.to_s,m.kind,m.name,m.visibility,branches(m)] }
  end
end
baseline = pin(ARGV.fetch(3),"d63a02e0dd2bbc109bfc9ede8bbd9c409f429c191622eb5d25c3b3e7f59057ba")
before = read_methods(baseline)
pat = "def self.traffic_range: () -> ([ ::Integer | nil, ::Integer | nil ])"
raise unless baseline.scan(pat).size == 1
final = "#{out}/full.rbs"
File.write(final,baseline.sub(pat,decl.members.first.location.source))
after = read_methods(File.read(final))
changes = before.zip(after).reject { |x,y| x==y }
raise unless changes.one? && before.size == after.size &&
  changes.first.last == ["::TrafficHelper",:singleton,:traffic_range,nil,branches(decl.members.first)]
