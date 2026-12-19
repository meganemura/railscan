require "json"
require "digest"

# Pipe-delimited rows, no header. Hash the exact extracted lines including LF.
path, sha = ARGV
abort "wrong table" unless Digest::SHA256.file(path).hexdigest == sha
rows = File.readlines(path,chomp: true).map do |text|
  values = text.split(" | ")
  raise "schema" unless values.size == 8
  owner,line,column,sql,nullable,default,fresh,assigned = values
  raise "column type" unless sql.match?(/\Avarchar(?:\(\d+\))?\z/)
  raise "nullable" unless %w[true false].include?(nullable)
  raise "observations" unless [fresh,assigned].all? { |k| %w[String NilClass].include?(k) }
  initial = default == "nil" ? nil : JSON.parse(default)
  raise "default" unless initial.nil? || initial.is_a?(String)
  {owner: owner,line: Integer(line),column: column,not_null: nullable == "false",default: initial,
   new: fresh,assigned: assigned,classes: true}
end
abort "empty" if rows.empty?
puts JSON.generate(rows)
