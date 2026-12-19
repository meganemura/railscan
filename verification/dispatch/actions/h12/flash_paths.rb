require "json"
require "digest"
root = ARGV.fetch(0)
src = "tmp/pre-flash/flash_hash.rbs"
rbs = File.read(src)
needs = %w[standard_flash stable_now no_proxy_replacement]
held = ENV.fetch("HOLD", "")
if !needs.include?(held)
  rbs.sub!("def now: () ?{ (untyped) -> untyped } -> untyped",
           "def now: () ?{ (untyped) -> untyped } -> ::ActionDispatch::Flash::FlashNow") or raise
  rbs << "\nclass ::ActionDispatch::Flash::FlashNow\n"
  unless held == "stable_writer"
    rbs << "  def []=: [V] (untyped, V) -> V\n"
  end
  rbs << "end\n"
end
File.write("#{root}/sig/sigfactory/action_dispatch/flash/flash_hash.rbs", rbs)
File.write("#{root}/flash_paths.json", JSON.pretty_generate({
  baseline: Digest::SHA256.file(src).hexdigest, held:,
  conditional: {"FlashHash#now" => needs, "FlashNow#[]=" => needs + ["stable_writer"]},
  effect: "on normal write, value stored and key scheduled for discard; no persistent read type"
}))
