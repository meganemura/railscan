# frozen_string_literal: true
require_relative "actions"
require "tmpdir"
require "rbs"

# Cross-check 1526's independently supplied fixture. Expected types
# are read only after inference. Never change the method population.
fixture = ARGV.fetch(0)
Dir.mktmpdir do |d|
  src = "#{d}/probe.rb"
  raise unless system("ruby",fixture,src)
  Actions.replay(src,"#{d}/all",[])
  require File.expand_path(fixture)
  read = ->(tag) { JSON.parse(File.read("#{d}/#{tag}/evidence.json")).fetch("rows") }
  all = read.call("all")
  raise unless all.size == CASES.size && all.map { _1["body"] } == CASES.keys
  all.each { |r| raise r.inspect unless r["result"] == CASES.fetch(r["body"]).split(" | ").sort.join(" | ") }
  RBS::Parser.parse_signature("class Sample\n#{File.read("#{d}/all/members.rbs")}\nend")
  %w[render redirect_to head].each do |rule|
    Actions.replay(src,"#{d}/#{rule}",[rule])
    rows = read.call(rule)
    raise unless rows.size == all.size
    rows.zip(all).each do |r,orig|
      relevant = r["body"].include?(rule == "redirect_to" ? "redirect_" : rule)
      raise r.inspect unless relevant ? r["result"].nil? : r["result"] == orig["result"]
    end
  end
end

Dir.mktmpdir do |dir|
  file = "#{dir}/more.rb"
  File.write(file, <<~SOURCE)
    class More < ActionController::Base
      def negative; false and return head :ok; end
      def fallback; false or return head :ok; end
      def no_result; raise; end
      def cleanup; begin; return false; ensure; return true; end; end
      def flag; if @ready; return false; else; render plain: "ok"; end; end
      def unknown; external if @flag; head :ok; end
      def unreachable; true or return render plain: "ok"; end
    end
  SOURCE
  [[],["render"]].each_with_index do |lost,i|
    out = "#{dir}/#{i}"
    Actions.replay(file,out,lost)
    rows = JSON.parse(File.read("#{out}/evidence.json")).fetch("rows")
    expected = ["false","true",nil,"true",i.zero? ? "::String | false" : nil,nil,"true"]
    raise rows.inspect unless rows.map { _1["result"] } == expected
    raise unless rows.fetch(5).fetch("hold").include?("unsupported")
  end
end

Dir.mktmpdir do |d|
  src = "#{d}/helpers.rb"
  File.write(src, <<~SOURCE)
    class Local < ActionController::Base
      def gate; return nil if @skip; true; end
      def index; gate; render plain: "ok"; end
      def nested; return index; end
      def fail_now; raise ArgumentError; end
      def rescue_call; begin; fail_now; rescue ArgumentError; head :ok; end; end
      def loop_a; loop_b; end
      def loop_b; loop_a; end
    end
  SOURCE
  run = lambda do |name,lost|
    out = "#{d}/#{name}"
    Actions.replay(src,out,lost)
    JSON.parse(File.read("#{out}/evidence.json")).fetch("rows")
  end
  rows = run.call("all",[])
  expected = ["nil | true","::String","::String",nil,"true",nil,nil]
  raise rows.inspect unless rows.map { _1["result"] } == expected
  raise unless rows.last(2).all? { _1["hold"] == "recursive helper" }
  gate = rows[1]["needs"].fetch(0)
  raise unless rows[2]["needs"].include?(gate)
  expected[1] = expected[2] = nil
  raise unless run.call("off",[gate]).map { _1["result"] } == expected
end
