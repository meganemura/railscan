require "json"
# Cache hit skips construction but never skips argument evaluation.
def evaluate(raw,hit)
  repos=JSON.parse(raw)
  return :cached if hit
  repos.sort_by { |r| r.fetch("full_name").downcase }
end
raise unless evaluate("{}",false)==[]
raise unless evaluate("42",true)==:cached
raise unless evaluate('[{"full_name":"A"}]',false).first["full_name"]=="A"
begin
  evaluate("42",false)
  raise
rescue NoMethodError => e
  raise unless e.name==:sort_by
end
begin
  evaluate("<html>",true)
  raise
rescue JSON::ParserError
end
