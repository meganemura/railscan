require "action_controller"
require "prism"
require "rbs"
require "open3"
require "digest"
require "json"

source = File.join(__dir__,"helper_fixture.rb")
raise unless Digest::SHA256.file(source).hexdigest=="2ee416500607f658edc68e7f706432da70329b21dd2d4d411da4cf3274fb4b14"
require source
class LeftController < ActionController::Base
  helper HelperFixture
end
class RightController < ActionController::Base
  helper HelperFixture
end
def lower(n)
  case n
  when Prism::StatementsNode
    raise unless n.body.one?
    lower(n.body.first)
  when Prism::StringNode then "text"
  when Prism::IntegerNode then "number"
  when Prism::TrueNode then "yes"
  when Prism::FalseNode then "no"
  when Prism::NilNode then "absent"
  when Prism::IfNode
    raise unless Prism::InstanceVariableReadNode===n.predicate && Prism::ElseNode===n.subsequent
    {branch:{left:lower(n.statements),right:lower(n.subsequent.statements)}}
  else raise n.class.to_s
  end
end
ast = Prism.parse_file(source)
raise unless ast.success?
defs = ast.value.statements.body.fetch(0).body.body
refs = defs.map do |m|
  ref = HelperFixture.instance_method(m.name)
  raise unless !m.receiver && ref.parameters.empty? && ref.owner==HelperFixture &&
    ref.source_location.take(2)==[source,m.location.start_line]
  ref
end
out = ARGV.fetch(0)
Dir.mkdir(out)
controllers = [LeftController,RightController]
[:original,:override,:private].each do |stage|
  RightController._helpers.prepend(Module.new { def heading = 1 }) if stage==:override
  LeftController._helpers.prepend(Module.new { private def active = false }) if stage==:private
  classes = controllers.map(&:view_context_class)
  pool = []
  plans = refs.map.with_index do |ref,i|
    indices = classes.map.with_index do |klass,h|
      m = klass.instance_method(ref.name)
      row = {host:h,publicLookup:klass.public_method_defined?(ref.name),
             effective:m.owner.equal?(ref.owner) && m==ref ? 1 : 2}
      pool << {methodId:i,row:row}
      pool.size-1
    end
    {query:{methodId:i,hosts:[0,1],refs:indices},body:lower(defs[i].body)}
  end
  file = "#{out}/#{stage}.json"
  File.write(file,JSON.generate([pool,plans]))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/ViewLiteral.lean",file)
  raise log unless ok.success?
  types = JSON.parse(log.lines.last)
  raise unless types.size==refs.size
  signatures = refs.map(&:name).zip(types).reject{|_,ts|ts.empty?}.to_h
  rbs = "#{out}/#{stage}.rbs"
  File.write(rbs,["interface _FixtureView",*signatures.map{|k,v|"  def #{k}: () -> (#{v.join(' | ')})"},"end"].join("\n")+"\n")
  decl = RBS::Parser.parse_signature(File.read(rbs)).last.fetch(0)
  raise unless decl.name.to_s=="_FixtureView" && decl.members.size==signatures.size
  decoded = decl.members.to_h do |m|
    raise unless m.overloads.one?
    method = m.overloads.first.method_type
    t = method.type
    raise unless !method.block && method.type_params.empty? && RBS::Types::Function===t &&
      t.required_positionals.empty? && t.optional_positionals.empty? && t.trailing_positionals.empty? &&
      !t.rest_positionals && t.required_keywords.empty? && t.optional_keywords.empty? && !t.rest_keywords
    t = method.type.return_type
    [m.name,(RBS::Types::Union===t ? t.types : [t]).map(&:to_s)]
  end
  raise unless decoded==signatures
  raise unless decoded.keys=={original:%i[heading page_size active label],
    override:%i[page_size active label],private:%i[page_size label]}.fetch(stage)
  controllers.each_with_index do |controller,i|
    view = classes[i].new(ActionView::LookupContext.new([]),{},controller.new)
    [false,true].each do |signed_in|
      view.instance_variable_set(:@signed_in,signed_in)
      decoded.each do |name,tags|
        value = view.public_send(name)
        actual = case value
        when true,false then "bool"
        when nil then "nil"
        else "::"+value.class.name
        end
        raise unless tags.include?(actual)
      end
    end
  end
  rows = refs.map{|r|decoded.fetch(r.name,[])}
  narrow = rows.map(&:dup)
  narrow.last.delete("nil")
  stale = rows.map(&:dup)
  stale[0] = stage==:original ? [] : ["::String"]
  read = "#{out}/#{stage}.read.json"
  File.write(read,JSON.generate([rows,narrow,stale,rows.reverse]))
  check,ok = Open3.capture2e("lean","--run","#{__dir__}/ViewLiteral.lean",file,read)
  raise check unless ok.success? && JSON.parse(check.lines.last)==[true,false,false,false]
  p [stage,decoded]
end
