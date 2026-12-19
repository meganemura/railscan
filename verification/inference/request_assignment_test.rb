require_relative "query_boundary"
require_relative "request_assignment"
require "action_controller"
require "action_controller/test_case"
require "tmpdir"

class SelectionController < ActionController::Base
  def value=(input)
    :different
  end
end

source = <<~SRC
  def outer; middle; end
  def middle; choose; end
  def choose
    respond_to do |format|
      format.html { self.value = params[:to] if params[:to] }
      format.json { render json: [1] }
    end
  end
SRC
SelectionController.class_eval(source)
defs = Prism.parse(source).value.statements.body
owner = "::SelectionController"
fn = defs.last
rhs = source.index("params[:to]")
key = [[owner],Digest::SHA256.hexdigest(fn.slice),rhs,"to"]
dispatch = [SelectionController.instance_method(:params),ActionController::Parameters.instance_method(:[])].map { "#{_1.owner}##{_1.name}" }
fact = {dispatch:,context:"scalar query or missing",types:["::String"],complete:true,boot:ActionPack::VERSION::STRING}
Dir.mktmpdir do |dir|
  File.write("#{dir}/probe.rbs", <<~RBS)
    class SelectionController
      def choose: () -> untyped
      def middle: () -> untyped
      def render: (untyped) -> ::String
    end
  RBS
  loader = RBS::EnvironmentLoader.new
  loader.add(path:Pathname(dir))
  builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
  solve = ->(facts,methods=defs) { CollectorExit.solve(builder,owner,methods,assignment:RequestAssignment.new(facts)) }
  raise unless solve.call({}).empty?
  [fact.merge(complete:false),fact.merge(dispatch:[]),fact.merge(types:%w[untyped])].each { raise unless solve.call({key=>_1}).empty? }
  changed = Prism.parse(source.sub("self.value","self&.value")).value.statements.body
  raise unless solve.call({key=>fact},changed).empty?
  fresh = [[owner],Digest::SHA256.hexdigest(changed.last.slice),rhs+1,"to"]
  raise unless solve.call({fresh=>fact},changed).empty?
  raise unless solve.call({key.dup.tap { _1[2] = source.rindex("params[:to]") }=>fact}).empty?
  broad = fact.merge(context:"scalar or nested",types:%w[::String ::ActionController::Parameters])
  arrays = broad.merge(context:"scalar, nested or string list",types:broad[:types]+["::Array[::String]"])
  raise unless solve.call({key=>arrays.merge(types:["::Array[untyped]"])}).empty?
  scope = {fields:["to"],boot:ActionPack::VERSION::STRING,standard_query_parser:true,
    standard_parameters:true,unmodified:true,no_body_key:true,no_route_key:true}
  query = ->(conditions) do
    CollectorExit.solve(builder,owner,defs,assignment:QueryBoundary.build(SelectionController,defs,conditions))
  end
  QueryBoundary::REQUIRED.each { |k| raise unless query.call(scope.except(k)).empty? }
  raise unless query.call(scope.merge(fields:["other"])).empty?
  rows = query.call(scope)
  raise unless rows.size == 3
  output = [QueryBoundary::ALIAS,"class SelectionController"]
  rows.each { |name,row| output << "  def #{name}: () -> #{row.fetch(:result)}" }
  output << "end"
  puts output
  RBS::Parser.parse_signature(output.join("\n"))
  [fact,broad,arrays].each do |ctx|
    rows = solve.call({key=>ctx})
    p [ctx,rows.transform_values { _1[:result] }]
    raise unless rows.size == 3 && rows.values.all? { _1[:types] == (ctx[:types]+["nil"]).sort }
  end
end

[[:html,nil,nil],[:html,"a","a"],[:html,{name:"b"},ActionController::Parameters],[:html,["a"],Array],[:json,nil,"[1]"]].each do |format,input,expected|
  c = SelectionController.new
  c.set_request! ActionController::TestRequest.create(c.class)
  c.set_response! ActionDispatch::TestResponse.new
  c.request.format = format
  c.params = {to:input}
  actual = c.outer
  p [format,actual]
  raise unless expected === actual
end

def query_value?(value)
  case value
  when String, nil, ActionController::Parameters then true
  when Array then value.all? { query_value?(_1) }
  else false
  end
end

["","to","to=x","to[]=a&to[]=b","to[][k]=x","to[][]=x","to[a]=1","to=hello&to[]=a"].each do |q|
  c = SelectionController.new
  request = ActionDispatch::Request.new(Rack::MockRequest.env_for("/?"+q))
  c.set_request! request
  c.set_response! ActionDispatch::TestResponse.new
  begin
    request.format = :html
    value = c.outer
    raise unless query_value?(value) && q != "to=hello&to[]=a"
    p [q,value]
  rescue ActionController::BadRequest
    raise unless q == "to=hello&to[]=a"
  end
end
