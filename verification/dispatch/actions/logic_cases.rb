require_relative "logic_paths"
{
  "false && opaque" => "(false)",
  "nil && opaque" => "(nil)",
  "true || opaque" => "(true)",
  "false || opaque" => nil,
  "true && opaque" => nil,
  "flash.empty? && opaque" => nil,
  "flash.empty? && session.keys.all? { |k| break 2 }" => nil,
  "s = request.env['x'].to_s; s == '' || s.match(/x/)" => "(true | ::MatchData | nil)",
  "s = request.env['x'].to_s; s == '' || s.match(/x/) { 7 }" => nil,
  "s = request.env['x'].to_s; s == '' || s.match(/x/) && flash.empty?" => "(true | nil | false)",
  "s = request.env['x'].to_s; s.match(/x/) || false" => "(::MatchData | false)",
  "!@user && session.keys.all? { |k| k } && flash.empty?" => "bool"
}.each do |code,expected|
  parsed = Prism.parse(code)
  raise code unless parsed.success?
  actual = LogicPaths.new.solve(parsed.value.statements.body)
  raise [code,expected,actual].inspect unless actual == expected
end
p ["","xy","zz"].map { |s| (s == "" || s.match(/x/)).class }
