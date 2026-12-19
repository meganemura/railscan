# frozen_string_literal: true
require_relative "fresh_delegate"

def candidate(value:"Note", types:"Note Movie", held:false)
  models = [{"name"=>"Shelf","path"=>"s","associations"=>[{"name"=>"items","macro"=>"has_many","held"=>held,"model"=>"Item","extensions"=>[]}]},
    {"name"=>"Item","path"=>"i","associations"=>[{"name"=>"subject","macro"=>"belongs_to","held"=>false}]},{"name"=>"Note"}]
  parse = ->(src) { Prism.parse(src).value.statements.body }
  sources = {"s"=>parse.call("def add(obj, opts); items.create! opts.merge(subject: obj); end"),
    "i"=>parse.call("delegated_type :subject, types: Objects::KINDS"),
    "t"=>parse.call("module Objects; KINDS = %w[#{types}]; end")}
  fn = parse.call("def build(s); s.add(#{value}.new, title: 'x').note; end").first
  projection = {result:"::Note?",contracts:[{key:%w[Shelf instance add]},{key:%w[Item instance note]}]}
  FreshDelegate.derive(fn,projection,sources,models)
end
raise unless candidate[:target] == "Note"
raise if candidate(value:"Movie") || candidate(types:"Movie") || candidate(held:true)
puts "fresh delegate candidate OK"
