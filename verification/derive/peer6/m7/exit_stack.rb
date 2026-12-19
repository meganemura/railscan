require "open3"
require "digest"
path = ARGV.fetch(0)
{"Body"=>"c873127b24f5af98deee5ed39eab6c1d8f2994a9ab21de90d1b88914a4d83869",
 "Cleanup"=>"b9d04b2cd56bf995db71b574bc0379354d7198026339e66dc633e5211777e2c5"}.each do |name,h|
  raise unless Digest::SHA256.file("#{path}/#{name}.lean").hexdigest==h
end
log,status=Open3.capture2e({"LEAN_PATH"=>path},"lean","--run","#{__dir__}/ExitStack.lean")
raise log unless status.success?
results=log.lines.map(&:chomp)
puts results.shift
ops=%w[ok break next return raise]
actual=ops.repeated_permutation(3).map do |actions|
  x,y,z=actions.zip(%w[a b c]).map do |op,v|
    "@seen='#{v}'; #{op=="ok" ? "" : op} '#{v}'"
  end
  # Only the five fixed actions and the three literal payloads are interpolated.
  host=Class.new
  host.class_eval <<~RUBY
    attr_reader :seen
    def test
      r=[nil].map do |i|
        begin
          begin
            #{x}
          ensure
            #{y}
          end
        ensure
          #{z}
        end
      end
      [:local,r]
    rescue RuntimeError => ex
      [:raised,ex.message]
    end
  RUBY
  obj=host.new
  r=obj.test
  raise unless obj.seen=="c"
  case r
  in [:local,[v]] then "map-#{v}"
  in [:local,String=>v] then "break-#{v}"
  in [:raised,v] then "raise-#{v}"
  in String then "return-#{r}"
  end
end
raise unless results==actual && results.size==125
p results.tally
