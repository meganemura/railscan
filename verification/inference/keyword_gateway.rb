# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require "prism"
require_relative "keyword_inline"
module KeywordGateway
  def trace_keyword(row)
    File.open(Thread.current.fetch(:keyword_log),"a") { |f| f.puts JSON.generate(row) }
  end

  def calls(paths=[])
    super.map do |call|
      next call unless call.name == "new" && call.path.end_with?(".rb")
      trace_keyword(call.to_h) if call.path.end_with?("entry_probe.rb")
      next call unless Thread.current[:expand] && call.spread == "a keyword splat" && call.kind == "typed"
      source = File.binread(File.join(@root,call.path))
      tree = Prism.parse(source)
      next call unless tree.success?
      nodes = [tree.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      sites = nodes.grep(Prism::CallNode).select { _1.name == :new && _1.location.start_line == call.line }
      next call unless sites.one? && call.arguments.empty? && call.keywords.empty?
      fields = KeywordInline.fields(sites.first,nodes) or next call
      next call unless call.receiver == "const" && call.receiver_type == "singleton(::#{sites.first.receiver.name})"
      next call unless call.reached == ["::#{sites.first.receiver.name}.new"]
      trace_keyword(source:Digest::SHA256.hexdigest(source),line:call.line,fields:,target:call.reached)
      call.with(spread:nil,keywords:fields)
    end
  end
end
(ARGV.first == "scarp" ? Sigfactory::ScarpProject : Sigfactory::Project).prepend(KeywordGateway)
$stdout.sync = true
Dir.mktmpdir do |dir|
  Shop.copy(dir,database:true)
  File.write(File.join(dir,Sigfactory::Init::CONFIG),"\nSigfactory.types_from_bodies = true\n",mode:"a")
  program = +<<~APP
    class EntryProbe
      def self.sample
        EntryProbe.new(**{name: "article", rank: 2, ratio: 0.5})
      end
      def initialize(name:, rank:, ratio:)
        @name = name
        @rank = rank
        @ratio = ratio
      end
      def name
        @name
      end
      def rank
        @rank
      end
      def ratio
        @ratio
      end
    end
  APP
  program.sub!("rank: 2,", 'rank: (ENV["ALT"] ? 2 : "2"),') if ENV["FIELD"]
  if ENV["LOCAL"]
    program.sub!('EntryProbe.new(**{name: "article", rank: 2, ratio: 0.5})', <<~CODE.chomp)
      options = ENV["ALT"] ? {name: "article", rank: 2, ratio: 0.5} : {name: "other", rank: "2", ratio: 1.5}
      EntryProbe.new(**options)
    CODE
    program.sub!("EntryProbe.new", "options[:rank] = ENV['RANK']; EntryProbe.new") if ENV["WRITE"]
  end
  if ENV["EXTERNAL"]
    program.sub!("  def initialize", "  def self.other(input)\n    EntryProbe.new(**input)\n  end\n  def initialize")
  end
  diagnostics = []
  File.write(File.join(dir,"app/models/entry_probe.rb"),program)
  arms = [false,true,false].map do |on|
    Thread.current[:expand] = on
    log = Thread.current[:keyword_log] = File.join(dir,"keyword.log")
    File.write(log,"")
    FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::RESULTS))
    status,out,err = Shop.sigfactory(dir,"rbs")
    raise [out,err].inspect unless status.zero?
    puts File.readlines(log).uniq
    row = {boot:Digest::SHA256.file(File.join(dir,".sigfactory/facts.json")).hexdigest,
      rbs:File.read(File.join(dir,"sig/sigfactory/entry_probe.rbs"))}
    if ENV["CHECK_FROZEN"]
      status,report,err = Shop.sigfactory(dir,"check","--frozen")
      raise [status,err].inspect unless [0,1].include?(status) && err.match?(/\d+ diagnostics?/)
      diagnostics << [status,report,err]
      puts "diagnostics #{err.strip} #{Digest::SHA256.hexdigest(report)}"
    end
    puts JSON.generate(row)
    row
  end
  raise diagnostics.inspect if diagnostics.uniq.size > 1
  raise unless arms.first == arms.last && arms.map { _1[:boot] }.uniq.one?
end
