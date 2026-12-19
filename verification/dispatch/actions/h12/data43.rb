require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
needs = %w[entry_comments standard_iteration stable_members no_alias_mutation]
active = !held.intersect?(needs)
collection = "(::Array[::Comment] | ::Comment::ActiveRecord_Relation)"
pins = {}
{"comment"=>"tokenize", "hotspot_doc"=>"build_all"}.each do |model,method|
  file = "#{root}/app/models/#{model}.rb"
  base = "tmp/pre-data43/#{model}.rbs"
  pins[model] = [file,base].map { |p| Digest::SHA256.file(p).hexdigest }
  text = File.read(base)
  if active
    text.sub!("def self.#{method}: (untyped comments", "def self.#{method}: (#{collection} comments") or raise
  end
  File.write("#{root}/sig/sigfactory/#{model}.rbs",text)
end
File.write("#{root}/data43-proof.json",JSON.pretty_generate({pins:,needs:,active:,collection:}))
db = File.read("tmp/pre-data43/database.rbs")
sql = "select doc, term from v where length(term) > 2"
sql_needs = %w[fts5_instance integer_rowid text_term array_rows stable_execute closed_query_sites]
query = !held.intersect?(sql_needs)
if query
  raise unless pins["comment"].first == "6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
  db.sub!("  def execute: ", "  def execute: (#{sql.inspect} sql) -> ::Array[[::Integer, ::String]]\n             | ") or raise
end
File.write("#{root}/sig/sigfactory/sq_lite3/database.rbs",db)
File.write("#{root}/fts43-proof.json", JSON.pretty_generate({sql:,sql_needs:,query:}))
tokens = File.read("tmp/pre-data43/tokens.rbs")
if !held.include?("data_new")
  tokens.sub!("(untyped comment, untyped tokens) ?{ (?) -> untyped } -> instance",
              "[C, V] (C comment, V tokens) ?{ (?) -> untyped } -> (instance & ::_TokenMembers[C, V])") or raise
  tokens << <<~RBS

    interface _TokenMembers[C, V]
      def comment: () -> C
      def tokens: () -> V
    end
  RBS
end
File.write("#{root}/sig/sigfactory/comment/tokens.rbs",tokens)
file = "app/models/comment.rb"
src = File.read("#{root}/#{file}")
fallback = src.b.index("[]",src.b.index("tokens_by_id.fetch"))
raise unless src.byteslice(fallback,2) == "[]"
use = active && query && !held.intersect?(%w[data_new fresh_default])
File.write("#{root}/empty_tokens.tsv",use ? "#{file}\n#{fallback}\t[]\t::String\n\n#{src}" : "")
File.write("#{root}/token-deps43.json", JSON.pretty_generate({
  held:, verified: false, pins:, query:, active:, use:,
  construction: !held.include?("data_new"),
  entries: ["relation from Comment.where", "singleton array from sync!"],
  assumptions: %w[normal_job_deserialization persisted_id ordinary_each ordinary_map standard_Data_new
                  generated_readers no_override no_mutation_before_use],
  limits: "No conclusion about arbitrary external constructors or later writes via aliases"
}))
