require_relative "nil_sites"
require "tmpdir"
Dir.mktmpdir do |dir|
  path = File.join(dir,"app/models")
  FileUtils.mkdir_p(path)
  File.write(File.join(path,"thing.rb"),<<~SRC)
    class Thing
      def clear
        self.title = nil
        self[:title] = nil
        write_attribute(:title,nil)
        update_column(:title,nil)
        public_send(:title=,nil)
        update!(title: nil)
        self.attributes = { title: nil }
        where(title: nil)
        opts = { title: nil }
        self&.title = nil
      end
    end
  SRC
  rows = NilSites.scan(dir)
  raise unless rows.size == 8 && rows.all? { |r| r[:column] == "title" }
  schema = File.join(dir,"schema.rb")
  File.write(schema,<<~SRC)
    create_table "things" do |t|
      t.string "title", null: false
      t.string "other"
      t.index ["other"]
    end
  SRC
  cols = NilSites.schema(schema).fetch("things")
  raise unless cols.fetch("title")[:nn] && !cols.fetch("other")[:nn]
end
puts "8 literal writers, 2 non-writers and column flags checked"
