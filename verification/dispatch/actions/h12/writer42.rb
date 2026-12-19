require "digest"
require "json"
root = ARGV.fetch(0)
pin = Digest::SHA256.file("#{root}/app/models/message.rb").hexdigest
raise unless pin == "44509518f438ac0405553235fc09691b4f0a088a60e92d70772a60122ba82685"
base = "tmp/pre-writer42/message.rbs"
text = File.read(base)
needs = %w[unchanged_formal normal_assignment standard_errors_add method_not_assignment]
active = !needs.include?(ENV["HOLD"])
if active
  text.sub!(/^(  def recipient_username=: .*\n    \| )\(untyped username\).*$/) { $1 + "[T] (T username) ?{ (?) -> untyped } -> (T | ::ActiveModel::Error)" } or raise
end
File.write("#{root}/sig/sigfactory/message.rbs",text)
File.write("#{root}/writer42-proof.json", JSON.pretty_generate({pin:, base: Digest::SHA256.file(base).hexdigest, needs:, active:}))
