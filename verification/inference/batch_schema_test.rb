# frozen_string_literal: true
require_relative "batch_schema"
require_relative "batch_cache"

schema = <<~RUBY_SCHEMA
  create_table "orders", id: false do |t|
    t.bigint "id", null: false
    t.integer "amount"
    t.string "code", null: false
  end
RUBY_SCHEMA
model = <<~APP
  class Order
    def self.index(ids)
      rows = where(id: ids).select(:id,:amount,:code)
      rows.each_with_object({}) do |row,out|
        out[row.id] = {price: row.amount, ref: row.code}
      end
    end
  end
APP
def derive(schema,table,src)
  cols = BatchSchema.columns(schema,table) or return
  tree = Prism.parse(src)
  raise unless tree.success?
  model = tree.value.statements.body.first
  model.body.body.grep(Prism::DefNode).filter_map do |fn|
    proof = BatchSchema.hypothesis(fn,model.name.to_s,cols) or next
    [fn.name,proof.merge(schema:Digest::SHA256.hexdigest(schema),table:table,model:Digest::SHA256.hexdigest(src))]
  end.to_h
end
fact = derive(schema,"orders",model).fetch(:index)
raise unless fact[:lookup] == "{ price: ::Integer?, ref: ::String }?"
raise unless derive(schema,"orders",model.sub(":amount,:code",":amount")).empty?
raise unless derive(schema.sub("integer","money"),"orders",model).empty?
raise if derive(schema+schema,"orders",model)
raise unless derive(schema,"orders",model.sub("row.amount","row.adjusted")).empty?
def write(expr,record)
  BatchAssign.transfer(Prism.parse(expr).value.statements.body.first,record)
end
raise if write("a,b = h&.values_at(:ref)",fact[:lookup])
raise if write("a,a = h&.values_at(:ref,:price)",fact[:lookup])
raise if write("a,*b = h&.values_at(:ref,:price)",fact[:lookup])
raise unless write("a,b = h&.values_at(:ref,:price)",fact[:lookup])[:slots] == ["::String?","::Integer?"]
[nil,{ref:"A",price:nil},{ref:"B",price:1}].each do |h|
  a,b = h&.values_at(:ref,:price)
  raise unless [a,b] == (h ? [h[:ref],h[:price]] : [nil,nil])
end
exit if ARGV.empty?
root = ARGV.first
files = %w[db/schema.rb app/models/vote.rb app/controllers/search_controller.rb app/models/comment_vote_hydrator.rb]
schema,model,controller,consumer = files.map { File.read(File.join(root,_1)) }
facts = derive(schema,"votes",model)
raise unless facts.size == 3 && facts.values.all? { !_1[:boot] && !_1[:verified] }
klass = Prism.parse(consumer).value.statements.body.last
plan = BatchCache.shape(klass,:@votes)
ivar = facts.fetch(plan[:call].name)
raise unless ivar[:result].start_with?("::Hash[::Integer?,")
ast = Prism.parse(controller).value
assign = ast.breadth_first_search { Prism::MultiWriteNode === _1 }
binding = ast.breadth_first_search { Prism::LocalVariableWriteNode === _1 && _1.name == :votes }
raise unless assign.value.receiver.name == :[] && assign.value.receiver.receiver.name == binding.name
story = facts.fetch(binding.value.name)
result = BatchAssign.transfer(assign,story[:lookup])
raise unless result[:writes].map { _1.last(2) } == [[:current_vote=,"::Integer?"],[:current_vote_reason=,"::String?"]]
puts JSON.generate(facts:,conditional_ivar:ivar[:method],writes:result,producer:story[:method],
  consumer_hashes:[controller,consumer].map { Digest::SHA256.hexdigest(_1) },
  pending:"boot and dispatch, exact local reaching definition and writes, reader types, setter identities, non-escaping records")
