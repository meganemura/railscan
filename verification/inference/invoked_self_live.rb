# frozen_string_literal: true
require "active_record"
require "sqlite3"
require_relative "invoked_self"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:entries)
class Entry < ActiveRecord::Base; end
samples = {"::ActiveRecord::QueryMethods"=>Entry.all,"::Arel::SelectManager"=>Entry.arel_table.project(:id)}
input = File.readlines(ARGV.fetch(0)).grep(/^\{"owner/).map { JSON.parse(_1) }
hits = input.filter_map do |row|
  receiver = samples.fetch(row["owner"])
  token = InvokedSelf.snapshot(receiver,row["name"].to_sym) or next
  snap = InvokedSelf.current(receiver,row["name"].to_sym,token) or next
  next unless snap[:digest] == row.dig("origin","digest") && snap[:line] == row["line"] &&
    "::"+snap[:owner] == row["owner"]
  snap
end
p [input.size,hits.size,hits.map { _1[:receiver] }.tally]
hits.each { puts JSON.generate(_1) }
relation = Entry.all
raise unless relation.limit!(1).equal?(relation)
manager = Entry.arel_table.project(:id)
raise unless manager.order(:id).equal?(manager)
