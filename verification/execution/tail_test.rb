require_relative "tail_sites"

class Early
  attr_reader :sent
  def fwd(x)
    @sent = true
    x
  end
end

cases = {
  "LocalVariableRead"=>"x = 3; return 7 if flag; x",
  "If"=>"if (flag || (return 7)); 3; else; 4; end",
  "Call"=>"fwd((flag && 3 || (return 7)))",
  "Return"=>"return (flag ? 3 : 7)"
}
expected = []
data = cases.map do |kind,body|
  src = "def test(flag); #{body}; end"
  parse = Prism.parse(src)
  raise unless parse.success?
  d = parse.value.statements.body.first
  sha = Digest::SHA256.hexdigest(src)
  row = TailSites.extract(d,kind,sha)
  raise if !row || TailSites.extract(d,kind == "Call" ? "If" : "Call",sha)
  Early.class_eval(src)
  [false,true].each do |flag|
    obj = Early.new
    value = obj.test(flag)
    expected << [{"normal"=>{"v"=>{"num"=>{"i"=>value}}}},obj.sent ? {"bool"=>{"b"=>true}} : "null"]
  end
  JSON.generate(row.fetch(:ir))+"\n"
end.join
out,status = Open3.capture2("lean","--run","TailFixture.lean",stdin_data:data)
abort out unless status.success?
actual = out.lines.map { |l| JSON.parse(l) }
raise actual.inspect unless expected == actual && actual.count { |_,sent| sent != "null" } == 1
puts "Prefix, predicate, argument and explicit return: eight exits, four wrong shapes rejected"
