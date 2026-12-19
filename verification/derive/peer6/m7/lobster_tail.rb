require_relative "forward_catalog"
app,base,rbs,out = ARGV
FileUtils.mkdir_p(out)
slots = JSON.parse(pin("#{base}/actual.json","05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"))
schema = pin("#{app}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
raise unless schema[/create_table "stories".*?^  end/m].include?('t.string "short_id"')
code = pin(rbs,"7de0500b8a0345417a0107180144a25c1b2bca9faef1f7c06cc2d3b949254f7b")
methods = RBS::Parser.parse_signature(code).last.flat_map do |d|
  next [] unless d.respond_to?(:members)
  d.members.grep(RBS::AST::Members::MethodDefinition).map { |m| [d.name.to_s,m] }
end
find = lambda do |owner,kind,name|
  found = methods.select { |o,m| o==owner && m.kind==kind && m.name==name }
  raise unless found.one? && found.first.last.overloads.one?
  found.first.last
end
sources = {
  "@user.ids_replied_to(comment_ids)"=>["::User",:instance,:ids_replied_to],
  "IntervalHelper.interval_start(length)"=>["::IntervalHelper",:singleton,:interval_start],
  "generate_id"=>["::ShortId::CandidateId",:instance,:generate_id]
}
rows = []
slots.each_with_index do |(key,typ),i|
  (owner,side,name),file,digest,span,pos = JSON.parse(key)
  next unless name=="initialize" && !typ
  raise unless side=="instance"
  tree = Prism.parse(pin("#{app}/#{file}",digest))
  raise unless tree.success?
  node = tree.value.breadth_first_search do |n|
    Prism::DefNode===n && n.name==:initialize &&
      [n.location.start_line,n.location.start_offset,n.location.end_offset]==span
  end
  raise unless node
  init = find.call(owner,:instance,:initialize)
  sig = init.overloads.first.method_type.type
  args = sig.required_positionals + sig.optional_positionals
  raise unless init.visibility==:private && sig.return_type.to_s=="void" && args.size==pos
  facts = {}
  lower = lambda do |x|
    case x
    when Prism::InstanceVariableWriteNode
      next({store:{rhs:lower.call(x.value)}})
    when Prism::IfNode
      if x.predicate.slice=="short_id_or_story.is_a?(Story)"
        raise unless args.first.type.to_s=="::Story"
        next lower.call(x.statements.body.last)
      end
      if x.subsequent
        next({branch:{yes:lower.call(x.statements.body.last),no:lower.call(x.subsequent.statements.body.last)}})
      end
    when Prism::CallNode
      if x.attribute_write?
        raise unless x.receiver.slice=="self" && x.arguments.arguments.one?
        next({store:{rhs:lower.call(x.arguments.arguments.first)}})
      end
    end
    k=x.slice
    facts[k] = if sources.key?(k)
      ret = find.call(*sources[k]).overloads.first.method_type.type.return_type
      (RBS::Types::Union===ret ? ret.types : [ret]).map(&:to_s)
    elsif Prism::LocalVariableReadNode===x
      [args.fetch(node.parameters.requireds.map(&:name).index(x.name)).type.to_s]
    else
      {"0"=>["::Integer"],"nil"=>["nil"],"{}"=>["::Hash[::Integer?, bool]"],
       "short_id_or_story.short_id"=>["::String","nil"]}.fetch(k)
    end
    {source:{key:k}}
  end
  expr = lower.call(node.body.body.last)
  rows << {slot:i,key:key,expr:expr,facts:facts.to_a}
end
raise unless rows.size==7
tests = rows + rows.flat_map { |r| r[:facts].map { |f| r.merge(facts:r[:facts]-[f]) } }
path = "#{out}/inputs.json"
File.write(path,JSON.generate(tests))
log,status = Open3.capture2e("lean","--run","#{__dir__}/LobsterTail.lean",path)
puts log
raise unless status.success?
answers = JSON.parse(log.lines.last)
raise unless answers.size==tests.size && answers.drop(7).all?(&:nil?) && answers.take(7).none?(&:nil?)
File.write("#{out}/tails.json",JSON.generate(rows.zip(answers).map { |r,a| r.merge(result:a) }))
require "active_support/core_ext/object/blank"
class Story < Struct.new(:short_id); end
module Vote
  def self.comment_votes_by_user_for_comment_ids_hash(*) = {}
  def self.comment_vote_summaries(*) = {}
end
module IntervalHelper
  def self.interval_start(length) = Time.at(length)
end
class Actor
  def id = 8
  def ids_replied_to(ids) = ids.to_h { |i| [i,true] }
end
inputs = {
  554=>[[[],nil],[[Actor.new],Actor.new]],
  567=>[[Object.new,1,5]],
  602=>[["day",Object.new]],
  825=>[[{results_count:2},nil]],
  847=>[[Story]],851=>[[Story]],
  976=>[[Story.new(nil)],[Story.new("abc")]]
}
rows.each do |r|
  _,file,digest,(_,first,last),_ = JSON.parse(r[:key])
  src = pin("#{app}/#{file}",digest).byteslice(first...last)
  klass = Class.new do
    attr_accessor :klass
    def generate_id = "test"
    def time_interval(_) = 0
    def generation_attempts=(v)
      :ignored
    end
    def id=(v)
      :ignored
    end
  end
  klass.class_eval(src,file)
  inputs.fetch(r[:slot]).each do |args|
    result = klass.allocate.send(:initialize,*args)
    raise unless klass.new(*args).instance_of?(klass)
    checks = {"::Hash[::Integer?, bool]"=>->(v){ Hash===v && v.all? { |k,x| (k.nil? || Integer===k) && [true,false].include?(x) } },
              "::Integer"=>Integer,"::Time"=>Time,"::String"=>String,"nil"=>NilClass}
    raise unless answers.fetch(rows.index(r)).any? { |type| checks.fetch(type) === result }
    p [r[:slot],result]
  end
end
