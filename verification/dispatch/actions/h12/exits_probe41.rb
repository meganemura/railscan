require "digest"
src = "#{ARGV.fetch(0)}/app/models/short_id.rb"
raise unless Digest::SHA256.file(src).hexdigest == "ee84955c6c8cb0496c3ec1b8328a8f12d59bc1aff57afd05b2ea61c1d1ce22bb"
module Utils
  def self.random_str(n) = "A" * n
end
load src
klass = Class.new do
  def self.exists?(*) = false
end
raise unless ShortId.new(klass).generate == "aaaaaa"
id = ShortId::CandidateId.new(klass)
id.id = 7
raise unless id.to_s == 7
def klass.exists?(*) = true
begin
  ShortId.new(klass).generate
  raise "unexpected return"
rescue RuntimeError => e
  raise unless e.message == "too many hash collisions"
end
