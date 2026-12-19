# frozen_string_literal: true
# Cross an object boundary, including an uninitialized read, a call
# forwarding the result and a block. No RBS is provided for this class.
ENV["SIGFACTORY_LAST_STATEMENT"] = "1"
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "gateway_fixture"
require_relative "gateway_dispatch"
require_relative "gateway_scarp"
require_relative "identity_edge" if ENV["IDENTITY_EDGE"] == "1"
require_relative "map_on" if ENV["PROJECT_BLOCKS"] == "1"
if ARGV.first == "scarp"
  raise unless Sigfactory::ScarpProject.available?
  Sigfactory::ScarpProject.prepend(GatewayScarp)
elsif ARGV.first == "steep"
  Sigfactory::Project.prepend(ExitGateway)
else
  raise ARGV.first
end
if ENV["IDENTITY_EDGE"] == "1"
  (ARGV.first == "scarp" ? Sigfactory::ScarpProject : Sigfactory::Project).prepend(IdentityEdge)
end
$stdout.sync = true
Dir.mktmpdir do |dir|
  GatewayFixture.write(dir)
  variant = ENV.fetch("FORWARD", "off")
  extra = case variant
  when "off" then ""
  when "closed", "open"
    <<~RUBY
      def save(value)
        stash(Order.new.report_total(value))
      end

      def maybe_save(value)
        stash(#{variant == "open" ? "value" : "Order.new.report_optional(value)"})
      end

      def saved
        @saved
      end

      private def stash(entry)
        @saved = entry
      end
    RUBY
  else raise variant
  end
  model = <<~APP
    class ReportShelf
      def store(value)
        @last = Order.new.report_total(value)
      end

      def last
        @last
      end

      def dispatch(value)
        store(value)
      end

      def recent
        [1, 2].map { |n| Order.new.report_total(n) }
      end
    end
  APP
  model = model.delete_suffix("end\n") + "  " + extra + "\nend\n" unless extra.empty?
  File.write(File.join(dir,"app/models/report_shelf.rb"),model)
  if ENV["FORWARD_LOOKUP"] == "1"
    source = File.read(File.join(dir,"app/models/report_shelf.rb"))
    nodes = [Prism.parse(source).value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    GatewayDispatch.install(dir,extra:nodes.grep(Prism::DefNode).map { _1.name.to_s })
  end
  log = File.join(dir,"evidence.jsonl")
  facts = File.join(dir,".sigfactory/facts.json")
  replay = ENV["RELOAD_EDGE"] == "1"
  shelf = File.join(dir,"app/models/report_shelf.rb")
  original = File.read(shelf)
  if replay
    raise unless variant == "closed" && ENV["FORWARD_LOOKUP"] == "1" && ENV["IDENTITY_EDGE"] == "1"
  end
  boots = []
  arms = (replay ? [false,true,true,true,false] : [false,true,false]).each_with_index.map do |enabled,index|
    if replay && [2,3].include?(index)
      File.write(shelf,index == 2 ? original.sub("stash(Order.new.report_optional(value))","stash(value)") : original)
      FileUtils.rm_f(File.join(dir,".sigfactory/lookup.jsonl"))
      status,out,err = Shop.sigfactory(dir,"facts")
      raise [status,out,err].inspect unless status.zero?
    end
    Thread.current[:project_blocks] = enabled && ENV["PROJECT_BLOCKS"] == "1"
    table = enabled && GatewayBoot.table(Sigfactory::Facts.load(facts),Shop.declarations)
    table.coverage.lookup = GatewayDispatch.read(dir) if enabled && ENV["FORWARD_LOOKUP"] == "1"
    Thread.current[:gateway_owners] = enabled && GatewayBoot.getters(table)
    Thread.current[:gateway_table] = table
    Thread.current[:gateway_boot] = enabled && Digest::SHA256.file(facts).hexdigest
    Thread.current[:gateway_log] = log
    FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::RESULTS)) unless replay && [2,3].include?(index)
    status,out,err = Shop.sigfactory(dir,"rbs")
    raise [status,out,err].inspect unless status.zero?
    boots << Digest::SHA256.file(facts).hexdigest
    text = %w[order report_shelf].flat_map do |name|
      rows = File.readlines(File.join(dir,"sig/sigfactory/#{name}.rbs"))
      name == "order" ? rows.grep(/def report_/) : rows.grep(/def |@last|@saved/)
    end
    puts JSON.generate(enabled:,boot:boots.last,text:)
    text
  end
  if replay
    raise "stale" unless boots[2] != boots.first && arms[1] == arms[3] && arms[2] != arms[1]
    boots.delete_at(2)
  end
  raise unless boots.uniq.one? && arms.first == arms.last && arms.all? { _1.grep(/def /).size == (extra.empty? ? 8 : 12) }
  puts File.readlines(log).uniq
end
