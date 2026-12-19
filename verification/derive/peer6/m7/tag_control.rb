require_relative "tag_buffer_probe"
require "prism"
require "open3"
class BufferHost
  def once(&block) = pass(&block)
  def pass = yield
end
def project(n)
  case n
  when Prism::StatementsNode
    n.body.map { |x| project(x) }.reduce { |a,b| {seq:{a:,b:}} } || "pure"
  when Prism::StringNode,Prism::IntegerNode then "pure"
  when Prism::BreakNode then n.slice == "break 42" ? "leave" : "unknown"
  when Prism::BeginNode
    return "unknown" if n.rescue_clause || n.else_clause || !n.ensure_clause
    {cleanup:{a:project(n.statements),b:project(n.ensure_clause.statements)}}
  when Prism::CallNode
    return "unknown" if n.receiver || n.arguments
    return "fail" if n.name == :raise && !n.block
    return "unknown" unless n.name == :once && Prism::BlockNode === n.block && !n.block.parameters
    {bind:{body:{relay:{body:project(n.block.body)}}}}
  else "unknown"
  end
end
samples = ["'ok'","break 42","once { break 42 }; 'ok'","once { once { break 42 } }; 'ok'",
  "once { break 42 }; break 42","begin; 'ok'; ensure; break 42; end",
  "begin; break 42; ensure; 'ok'; end","begin; raise; ensure; break 42; end",
  "begin; break 42; ensure; raise; end","raise; break 42",
  "once { begin; raise; ensure; break 42; end }; 'ok'",
  "begin; 'ok'; ensure; once { break 42 }; end"]
host = BufferHost.new
rows = samples.map do |body|
  src = "house_toolbar_button('bold') { #{body} }"
  tree = Prism.parse(src)
  raise unless tree.success?
  ir = project(tree.value.statements.body.first.block.body)
  value = begin
    host.instance_eval(src)
  rescue RuntimeError
    :raised
  end
  raise unless value == 42 || value == :raised || value.is_a?(ActiveSupport::SafeBuffer)
  [body,{relay:{body:ir}},value.is_a?(ActiveSupport::SafeBuffer) ? "buffer" : value]
end
out = ARGV.fetch(3)
File.write("#{out}/control.json",JSON.generate(rows))
path = "#{out}/body.json"
File.write(path,JSON.generate(rows.map { |r| r[1] } + [{bind:{body:"unknown"}},{choice:{a:"pure",b:"leave"}},{choice:{a:"pure",b:"fail"}}]))
log,status = Open3.capture2e("lean","--run","#{__dir__}/TagControl.lean",path)
puts log
raise unless status.success? && JSON.parse(log.lines.last) == rows.map { |r| r.last=="buffer" } + [false,false,true]
p rows.map(&:last).tally
