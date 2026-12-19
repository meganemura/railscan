require "active_record"
require "prism"
require "digest"
require "json"
raise unless ActiveRecord::VERSION::STRING == "8.1.4.1"
dir = ARGV.fetch(0)
root = "verification/targets/lobsters"
def pin(file, sha)
  data = File.read(file)
  raise file unless Digest::SHA256.hexdigest(data) == sha
  data
end
schema = pin("#{root}/db/schema.rb", "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
inputs = JSON.parse(pin("#{dir}/lobsters.json", "e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4"))
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
class Hat < ActiveRecord::Base; end
ActiveRecord::Base.connection.create_table(:hats)
rows = []
inputs.each do |path, sha, _|
  root_node = Prism.parse(pin("#{root}/#{path}", sha))
  raise path unless root_node.success?
  root_node.value.statements.body.grep(Prism::ClassNode).each do |c|
    next unless c.superclass&.slice == "ApplicationRecord" && Prism::StatementsNode === c.body
    owner = c.constant_path.slice
    methods = c.body.body.grep(Prism::DefNode).reject(&:receiver)
    calls = methods.flat_map do |m|
      next [] unless m.body
      queue = [m.body]
      queue.each { |n| queue.concat(n.compact_child_nodes) }
      queue.grep(Prism::CallNode).select do |n|
        !n.receiver && !n.arguments && !n.block && n.name.match?(/(?:_changed|\Asaved_change_to_\w+)\?\z/)
      end
    end
    next if calls.empty?
    table = owner.tableize
    block = schema.split(%Q{create_table "#{table}",}, 2).fetch(1).split("\n  end", 2).first
    fields = block.scan(/^    t\.(\w+) "(\w+)"/).to_h { |type, name| [name, type] }
    fields["id"] = "integer" unless block.lines.first.include?("id: false")
    hat = c.body.body.any? { |n| n.slice.split.join == "belongs_to:hat,optional:true" }
    raise owner if Object.const_defined?(owner, false)
    klass = Object.const_set(owner, Class.new(ActiveRecord::Base))
    specs = calls.map do |n|
      name = n.name.to_s
      raise name if methods.any? { |m| m.name == n.name }
      field = name.sub(/\Asaved_change_to_/, "").sub(/(?:_previously)?_changed\?\z|\?\z/, "")
      assoc = hat && field == "hat"
      column = assoc ? "hat_id" : field
      type = fields.fetch(column)
      {owner:, name:, field:, column:, type:, assoc:, path:, sha:, line: n.location.start_line}
    end
    ActiveRecord::Base.connection.create_table(table) do |t|
      specs.uniq { |s| s[:column] }.each do |s|
        t.column(s[:column], s[:type]) unless s[:column] == "id"
      end
    end
    klass.belongs_to :hat, optional: true if hat
    obj = klass.new
    specs.each do |s|
      name = s[:name]
      expected = klass.send(s[:assoc] ? :generated_association_methods : :generated_attribute_methods)
      raise name unless obj.method(name).owner == expected
      s[:binding] = expected.name
      values = [obj.public_send(name)]
      obj[s[:column]] = 1
      values << obj.public_send(name)
      obj.save!(validate: false)
      values << obj.public_send(name)
      raise name unless (values - [true,false]).empty?
      rows << s
    end
  end
end
p rows.map { |s| s[:name] }
File.write("#{dir}/dirty.json", JSON.generate(rows))
