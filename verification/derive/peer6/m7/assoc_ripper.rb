require "ripper"
require "json"
require "digest"
dir = ARGV.fetch(0)
path = "#{dir}/assoc_chain_sources.json"
raise unless Digest::SHA256.file(path).hexdigest == "05ab40b913cf19acb8f31cf61ed73327ae9e8635d99cccaab4dc19c27268eb9f"
def normalize(n)
  return n unless n.is_a?(Array)
  return n[1] if n[0].to_s.start_with?("@")
  n.map { |v| normalize(v) }
end
def leaf(key) = {leaf:{key:}}
def strict(owner,receiver,result) = {send:{owner:,receiver:,result:}}
def lower(body, env)
  case body
  in [:bodystmt, [[:binary, [:call, [:vcall, "topic"], ".", "present?"], :"&&",
      [:binary, [:call, [:vcall, "topic"], ".", "headline_id"], :== | :!=, [:vcall,"id"]]]], nil,nil,nil]
    {both:{first:leaf("present"),next:strict("Topic",leaf("Story#topic"),leaf("idComparison"))}}
  in [:bodystmt, [[:ifop, [:paren, [[:binary, [:method_add_arg, [:fcall,"new_record?"],[]], :"||",
      [:method_add_arg, [:fcall,"headline?"],[]]]]], [:var_ref,"self"], [:call,[:vcall,"topic"],".","headline"]]],nil,nil,nil]
    {ternary:{yes:leaf("selfStory"),no:strict("Topic",leaf("Story#topic"),env.fetch("headline"))}}
  in [:bodystmt, [[:call, [:vcall,"category"], "&.", "category"]],nil,nil,nil]
    {optional:{owner:"Category",receiver:leaf("Tag#category"),result:leaf("Category#category")}}
  in [:bodystmt, [[:assign,[:field,[:var_ref,"self"],".","category"],
      [:command_call,[:var_ref,"Category"],".","find_by",[:args_add_block,
       [[:bare_assoc_hash,[[:assoc_new,"category:",[:var_ref,"category"]]]]],false]]]],nil,nil,nil]
    {assign:{rhs:leaf("Category.find_by")}}
  in [:bodystmt, [[:method_add_block,[:call,[:zsuper],"&.","tap"],[:brace_block,nil,
      [[:opassign,[:field,[:method_add_arg,[:call,[:vcall,"it"],".","association"],
       [:arg_paren,[:args_add_block,[[:symbol_literal,[:symbol,"topic"]]],false]]],".","target"],"||=",[:var_ref,"self"]]]]]],nil,nil,nil]
    {safeTap:{receiver:leaf("Topic#super.headline")}}
  in [:bodystmt, [[:string_literal,[:string_content,String,
      [:string_embexpr,[[:call,[:vcall,"headline"],".","short_id"]]],String,
      [:string_embexpr,[[:call,[:vcall,"headline"],".","title"]]],String]]],nil,nil,nil]
    strict("Story",env.fetch("headline"),leaf("interpolate"))
  in [:bodystmt, [[:assign,[:var_field,"left"],[:call,[:var_ref,"story"],".","topic"]],
      [:if_mod,[:method_add_arg,[:fcall,"new_record?"],[]],[:method_add_arg,[:fcall,"save!"],[]]],
      [:assign,[:field,[:var_ref,"story"],".","topic"],[:var_ref,"self"]],
      [:assign,[:field,[:var_ref,"story"],".","topic_change_action"],[:var_ref,"action"]],
      [:call,[:var_ref,"story"],".","save!"],[:var_ref,"left"]],nil,nil,
      [:ensure,[[:assign,[:field,[:var_ref,"story"],".","topic_change_action"],[:var_ref,"nil"]]]]]
    {savedLocal:{initial:leaf("Story#topic")}}
  end
end
def parse(source)
  normalize(Ripper.sexp(source)) => [:program,[[:def,name,params,body]]]
  [name,params,body]
end
env = {}
rows = JSON.load_file(path).sort_by { |i,*| i == 1023 ? 0 : i }.map do |i,keys,source,_|
  (owner,side,method),file,sha,site,_ = JSON.parse(keys.first)
  bytes = File.binread("verification/targets/lobsters/#{file}")
  raise unless Digest::SHA256.hexdigest(bytes) == sha && bytes.byteslice(site[1]...site[2]) == source
  name,params,body = parse(source)
  params = params.last if params.first == :paren
  raise unless side == "instance" && name == method && params.first == :params &&
    params.drop(2).all?(&:nil?) && (params[1] || []).size + 1 == keys.size
  expr = lower(body,env)
  env[name] = expr if owner == "::Topic" && name == "headline"
  [i,expr]
end
File.write("#{dir}/assoc_raw.json",JSON.generate(rows.sort))

mutations = {
  998 => ["&.", "."],
  1023 => ["tap", "then"],
  1035 => ["story.save!\n    left", "story.save!\n    story"],
  1000 => ["find_by", "where"],
  937 => ["topic.headline", "topic"]
}
JSON.load_file(path).each do |i,_,source,_|
  next unless mutations.key?(i)
  changed = source.sub(*mutations.fetch(i))
  raise if changed == source
  body = parse(changed).last
  begin
    lower(body,env)
    raise "accepted #{i}"
  rescue NoMatchingPatternError
    next
  end
end
