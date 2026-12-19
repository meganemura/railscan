require_relative "collector_exit"
require "action_controller"
require "action_controller/test_case"

def fn(source)
  tree = Prism.parse("def f; #{source}; end")
  raise source unless tree.success?
  tree.value.statements.body.first
end

def group(src)
  CollectorExit.handlers(fn("respond_to { |f| #{src} }").body.body.last)
end
raise unless group("f.json; f.html { head :ok }").fetch(:json) == [nil]
["f.json; f.json", "f.json { |v| v.tablet }", "f.json { return 1 }", "f.json if x",
 "f.json { break }", "f.any", "other.html"].each { raise _1 if group(_1) }
raise unless JoinedExit.derive(nil,[],fn("return false if x; 'ok'"))[:result] == "(::String | false)"
raise unless JoinedExit.derive(nil,[],fn("return if x; true"))[:result] == "(nil | true)"
raise if JoinedExit.derive(nil,[],fn("return x if y; nil"))
class ProbeController < ActionController::Base
  def sample
    respond_to do |format|
      format.html { redirect_to "/home" }
      format.json { head :no_content }
      format.text { render plain: "ok" }
      format.xml
    end
  end
end
{html:302,json:true,text:"ok",xml:nil,rss: :raised}.each do |format,expected|
  c = ProbeController.new
  c.set_request! ActionController::TestRequest.create(c.class)
  c.set_response! ActionDispatch::TestResponse.new
  c.request.format = format
  begin
    actual = c.sample
  rescue ActionController::UnknownFormat
    actual = :raised
  end
  raise [format,actual].inspect unless actual == expected
  p [format,actual]
end
require "tmpdir"
Dir.mktmpdir do |dir|
  File.write("#{dir}/probe.rbs", <<~RBS)
    class Host
      def helper: (untyped) -> untyped
      def middle: () -> untyped
      def head: (untyped) -> true
    end
  RBS
  loader = RBS::EnvironmentLoader.new
  loader.add(path:Pathname(dir))
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
  solve = lambda do |source|
    parsed = Prism.parse(source)
    raise unless parsed.success?
    CollectorExit.solve(builder,"::Host",parsed.value.statements.body)
  end
  seed = "def helper(x); respond_to { |f| f.json; f.html { head x } }; end"
  chain = "def top; middle; end; def middle; helper(1); end; "
  raise unless solve.call(chain + seed).fetch(:top)[:types] == %w[nil true]
  raise unless solve.call(chain + seed + "; " + seed).empty?
  raise unless solve.call(chain + "def helper(x); middle; end").empty?
  raise if solve.call(chain.sub("helper(1)", "helper()") + seed).key?(:top)
end

plain = fn("return 'ok' if flag; nil")
raise if CollectorExit.derive(nil,[],plain)
raise unless CollectorExit.derive(nil,[],plain,{},allow_plain:true)[:types] == %w[::String nil]
raise if CollectorExit.derive(nil,[],fn("return unknown if x; nil"),{},allow_plain:true)
