require "json"
require "digest"
root = ARGV.fetch(0)
base = "tmp/pre-connection55/connection_handling.rbs"
held = ENV.fetch("HOLD","").split(",")
text = File.read(base)
rules = {
  "exec_query"=>["::ActiveRecord::Result",%w[standard_exec_query]],
  "select_all"=>["::ActiveRecord::Result",%w[synchronous_select]],
  "select_rows"=>["::Array[::Array[untyped]]",%w[synchronous_select]],
  "quote_string"=>["::String",%w[quote_string]],
  "update"=>["::Integer",%w[affected_rows]],
  "exec_delete"=>["::Integer",%w[affected_rows]],
  "execute"=>["untyped",%w[adapter_specific]],
  "insert"=>["untyped",%w[adapter_specific]]
}
unless held.include?("adapter")
  text.sub!("def connection: () ?{ (untyped) -> untyped } -> untyped", "def connection: () ?{ (untyped) -> untyped } -> ::ActiveRecord::ConnectionAdapters::AbstractAdapter") or raise
  text << "\nmodule ::ActiveRecord::ConnectionAdapters\nend\n"
  text << "class ::ActiveRecord::ConnectionAdapters::AbstractAdapter\n"
  rules.each do |name,(type,deps)|
    result = held.intersect?(deps) ? "untyped" : type
    args = name.start_with?("select_") ? "untyped query, ?untyped name, ?untyped binds" : "*untyped, **untyped"
    text << "  def #{name}: (#{args}) -> #{result}\n"
  end
  text << <<~RBS
    end
    class ::ActiveRecord::Result
      def rows: () -> ::Array[::Array[untyped]]
      def columns: () -> ::Array[::String]
      def to_a: () -> untyped
      def first: () -> untyped
      def length: () -> ::Integer
      def empty?: () -> bool
    end
  RBS
end
if ENV["EXPOSE_ROWS"] == "1"
  text.sub!("def first: () -> untyped", "def first: () -> ::Hash[::String, untyped]?")
  text.sub!("def to_a: () -> untyped", "def to_a: () -> ::Array[::Hash[::String, untyped]]")
end
File.write("#{root}/sig/sigfactory/active_record/connection_handling.rbs",text)
File.write("#{root}/connection55-proof.json",JSON.pretty_generate({rules:,held:,pin: Digest::SHA256.file(base).hexdigest}))
