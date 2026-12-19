require_relative "where_expansion"
require "prism"
require "json"
require "digest"
require "open3"
app,out = ARGV

def lower(n,peers={},seen=[])
  case n
  when Prism::NilNode, Prism::FalseNode then "falsy"
  when Prism::IntegerNode, Prism::TrueNode, Prism::StringNode then "truthy"
  when Prism::CallNode
    return "gap" if n.block || n.safe_navigation?
    args = n.arguments&.arguments || []
    return "gap" if n.name != :where && args.any?{|arg|Prism::SplatNode===arg || Prism::ForwardingArgumentsNode===arg}
    r = n.receiver ? lower(n.receiver,peers,seen) : "base"
    case n.name
    when :where
      return {whereChain:{r:}} if args.all? { |a| WhereExpansion.vanishes?(a) }
      return "gap" unless WhereExpansion.fragments(args).any?
      {whereArgs:{r:}}
    when :includes,:order
      args.empty? ? "gap" : {whereArgs:{r:}}
    when :not
      args.empty? ? "gap" : {negate:{r:}}
    when :or
      args.one? ? {unionOf:{l:r,r:lower(args.first,peers,seen)}} : "gap"
    else
      return "gap" if n.receiver || !args.empty? || seen.include?(n.name) || !peers.key?(n.name)
      lower(peers.fetch(n.name),peers,seen+[n.name])
    end
  else "gap"
  end
end
return unless $PROGRAM_NAME == __FILE__
rows = []
files = {}
Dir.glob("app/models/**/*.rb",base:app).sort.each do |path|
  src = File.binread("#{app}/#{path}")
  files[path] = Digest::SHA256.hexdigest(src)
  ast = Prism.parse(src)
  raise path unless ast.success?
  nodes = [ast.value]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
  defs = nodes.grep(Prism::CallNode).select{|n|n.name==:scope && n.arguments}
  bodies = defs.to_h do |n|
    name,fn = n.arguments.arguments
    raise n.slice unless !n.receiver && !n.block && n.arguments.arguments.size==2 && Prism::SymbolNode===name &&
      Prism::LambdaNode===fn && Prism::StatementsNode===fn.body && fn.body.body.one?
    [name.unescaped.to_sym,fn.body.body.first]
  end
  raise if bodies.size!=defs.size
  bodies.each do |name,body|
    rows << [path,name,body.location.start_line,body.slice,lower(body,bodies,[name])]
  end
end
raise unless rows.size==24
controls = ["nil","false","7","where","where.not(a: 1)","where(*xs)","where(**xs)","unknown.where(id: 1)","order(:x)","where(id: 1).or(7)"]
cases = rows.map(&:last)+controls.map{|src|lower(Prism.parse(src).value.statements.body.first)}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.generate({files:,rows:,controls:}))
file = "#{out}/cases.json"
File.write(file,JSON.generate(cases))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/ScopeBody.lean",file)
raise log unless ok.success?
flags = JSON.parse(log.lines.last)
p rows.zip(flags).reject(&:last)
p flags.last(controls.size)
raise unless flags==[true]*24+[true,true,false,false,true,false,false,false,true,false]
